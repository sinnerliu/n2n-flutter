#define _POSIX_C_SOURCE 200809L
#include "n2n_runner.h"

#include <android/log.h>
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <unistd.h>

#ifdef N2N_V2_BUILD
#define LOG_TAG "N2N_V2_ANDROID"
#define MGMT_PORT 5644
extern void setTraceLevel(int level);
#else
#define LOG_TAG "N2N_V26_ANDROID"
#define MGMT_PORT 5664
extern int traceLevel;
#endif

extern int n2n_edge_main(int argc, char *argv[]);

static pthread_mutex_t g_runner_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_t g_edge_thread;
static int g_thread_started = 0;
static volatile int g_is_running = 0;
static int g_wake_pipe[2] = {-1, -1};
static n2n_ohos_config_t g_cfg;
static n2n_ohos_stats_t g_stats;

static n2n_ohos_protect_cb g_protect_cb = NULL;
static n2n_ohos_log_cb g_log_cb = NULL;
static n2n_ohos_state_cb g_state_cb = NULL;

void n2n_ohos_set_callbacks(n2n_ohos_protect_cb protect_cb,
                            n2n_ohos_log_cb log_cb,
                            n2n_ohos_state_cb state_cb) {
    pthread_mutex_lock(&g_runner_lock);
    g_protect_cb = protect_cb;
    g_log_cb = log_cb;
    g_state_cb = state_cb;
    pthread_mutex_unlock(&g_runner_lock);
}

int n2n_ohos_get_tun_fd(void) { return g_cfg.tun_fd; }
int n2n_ohos_get_wake_fd(void) { return g_wake_pipe[0]; }
const n2n_ohos_config_t *n2n_ohos_get_config(void) { return &g_cfg; }

int n2n_ohos_protect_fd(int fd) {
    if (fd < 0) return -1;
    n2n_ohos_protect_cb cb = g_protect_cb;
    if (cb) {
        return cb(fd) ? 0 : -1;
    }
    return 0;
}

void n2n_ohos_log(int level, const char *msg) {
    if (!msg) return;
    int prio = (level <= 0) ? ANDROID_LOG_ERROR : ((level == 1) ? ANDROID_LOG_WARN : ANDROID_LOG_INFO);
    __android_log_print(prio, LOG_TAG, "%s", msg);
    n2n_ohos_log_cb cb = g_log_cb;
    if (cb) cb(level, msg);
}

void n2n_ohos_report_state(const char *state, const char *detail) {
    n2n_ohos_state_cb cb = g_state_cb;
    if (cb) cb(state ? state : "", detail ? detail : "");
}

void n2n_ohos_add_tx(uint64_t bytes) {
    __sync_fetch_and_add(&g_stats.tx_bytes, bytes);
    __sync_fetch_and_add(&g_stats.tx_packets, 1);
}

void n2n_ohos_add_rx(uint64_t bytes) {
    __sync_fetch_and_add(&g_stats.rx_bytes, bytes);
    __sync_fetch_and_add(&g_stats.rx_packets, 1);
}

void n2n_ohos_get_stats(n2n_ohos_stats_t *out_stats) {
    if (!out_stats) return;
    out_stats->tx_bytes = __sync_fetch_and_add(&g_stats.tx_bytes, 0);
    out_stats->rx_bytes = __sync_fetch_and_add(&g_stats.rx_bytes, 0);
    out_stats->tx_packets = __sync_fetch_and_add(&g_stats.tx_packets, 0);
    out_stats->rx_packets = __sync_fetch_and_add(&g_stats.rx_packets, 0);
}

int n2n_ohos_is_running(void) { return g_is_running; }

int n2n_ohos_query_mgmt(char *out_buf, size_t out_size) {
    if (!out_buf || out_size < 2) return -1;
    out_buf[0] = '\0';
    if (!g_is_running) return 0;

    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) return -1;

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(MGMT_PORT);
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);

#ifdef N2N_V2_BUILD
    const char *req = "\n";
#else
    const char *req = "status\n";
#endif
    if (sendto(fd, req, strlen(req), 0, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        close(fd);
        return -1;
    }

    size_t used = 0;
    char tmp[1500];
    while (used < out_size - 1) {
        fd_set rfds;
        FD_ZERO(&rfds);
        FD_SET(fd, &rfds);
        struct timeval tv;
        tv.tv_sec = 0;
        tv.tv_usec = (used == 0) ? 80000 : 20000;
        int rc = select(fd + 1, &rfds, NULL, NULL, &tv);
        if (rc <= 0) break;
        ssize_t n = recv(fd, tmp, sizeof(tmp) - 1, 0);
        if (n <= 0) break;
        size_t copy_len = (size_t)n;
        if (copy_len > out_size - 1 - used) copy_len = out_size - 1 - used;
        memcpy(out_buf + used, tmp, copy_len);
        used += copy_len;
        out_buf[used] = '\0';
#ifdef N2N_V2_BUILD
        if (strstr(out_buf, "Type \"help\"") != NULL) break;
#else
        if (strstr(out_buf, "Tx/rx:") != NULL && strchr(strstr(out_buf, "Tx/rx:"), '\n') != NULL) break;
#endif
    }

    close(fd);
    return (int)used;
}

static void add_arg(char **argv, int *argc, int max_args, const char *val) {
    if (*argc >= max_args - 1 || !val) return;
    argv[(*argc)++] = strdup(val);
}

static void free_args(char **argv, int argc) {
    for (int i = 0; i < argc; i++) {
        free(argv[i]);
        argv[i] = NULL;
    }
}

static void *edge_thread_entry(void *arg) {
    (void)arg;
    char *argv[48];
    int argc = 0;
    const int max_args = 48;
    char buf[128];

    memset(argv, 0, sizeof(argv));
    add_arg(argv, &argc, max_args, "edge");
    add_arg(argv, &argc, max_args, "-f");
    add_arg(argv, &argc, max_args, "-d");
    add_arg(argv, &argc, max_args, "android-tun");
    add_arg(argv, &argc, max_args, "-c");
    add_arg(argv, &argc, max_args, g_cfg.community);
    add_arg(argv, &argc, max_args, "-l");
    add_arg(argv, &argc, max_args, g_cfg.supernode);
    if (g_cfg.supernode2[0] != '\0') {
        add_arg(argv, &argc, max_args, "-l");
        add_arg(argv, &argc, max_args, g_cfg.supernode2);
    }

#ifdef N2N_V2_BUILD
    setTraceLevel(g_cfg.trace_level);
#else
    traceLevel = g_cfg.trace_level;
    if (g_cfg.ip_family == 4) add_arg(argv, &argc, max_args, "-4");
    else if (g_cfg.ip_family == 6) add_arg(argv, &argc, max_args, "-6");
#endif

    if (g_cfg.local_port > 0) {
        snprintf(buf, sizeof(buf), "%d", g_cfg.local_port);
        add_arg(argv, &argc, max_args, "-p");
        add_arg(argv, &argc, max_args, buf);
    }
    if (g_cfg.key[0] != '\0') {
        add_arg(argv, &argc, max_args, "-k");
        add_arg(argv, &argc, max_args, g_cfg.key);
    }

    if (strcmp(g_cfg.cipher, "none") == 0) add_arg(argv, &argc, max_args, "-A1");
    else if (strcmp(g_cfg.cipher, "tf") == 0 || strcmp(g_cfg.cipher, "twofish") == 0) add_arg(argv, &argc, max_args, "-A2");
    else if (strcmp(g_cfg.cipher, "aes") == 0) add_arg(argv, &argc, max_args, "-A3");
    else if (strcmp(g_cfg.cipher, "speck") == 0) add_arg(argv, &argc, max_args, "-A5");
    else add_arg(argv, &argc, max_args, "-A4");

#ifdef N2N_V2_BUILD
    if (g_cfg.ipv4[0] != '\0') {
        if (strcmp(g_cfg.ipv4, "dhcp") == 0) {
            add_arg(argv, &argc, max_args, "-a");
            add_arg(argv, &argc, max_args, "dhcp:0.0.0.0");
        } else {
            char ip_only[64] = {0};
            char mask_str[32] = "255.255.255.0";
            strncpy(ip_only, g_cfg.ipv4, sizeof(ip_only) - 1);
            char *slash = strchr(ip_only, '/');
            if (slash) {
                int plen = atoi(slash + 1);
                *slash = '\0';
                if (plen >= 0 && plen <= 32) {
                    uint32_t m = (plen == 0) ? 0U : (0xFFFFFFFFU << (32 - plen));
                    snprintf(mask_str, sizeof(mask_str), "%u.%u.%u.%u",
                             (m >> 24) & 0xFF, (m >> 16) & 0xFF, (m >> 8) & 0xFF, m & 0xFF);
                }
            }
            snprintf(buf, sizeof(buf), "static:%s", ip_only);
            add_arg(argv, &argc, max_args, "-a");
            add_arg(argv, &argc, max_args, buf);
            add_arg(argv, &argc, max_args, "-s");
            add_arg(argv, &argc, max_args, mask_str);
        }
    }
    if (g_cfg.header_encryption) add_arg(argv, &argc, max_args, "-H");
    if (g_cfg.enable_compress) add_arg(argv, &argc, max_args, "-z1");
#else
    if (g_cfg.ipv4[0] != '\0' && strcmp(g_cfg.ipv4, "dhcp") != 0) {
        add_arg(argv, &argc, max_args, "-a");
        add_arg(argv, &argc, max_args, g_cfg.ipv4);
    }
    if (g_cfg.ipv6[0] != '\0') {
        add_arg(argv, &argc, max_args, "-a");
        add_arg(argv, &argc, max_args, g_cfg.ipv6);
    }
    if (g_cfg.token[0] != '\0') {
        add_arg(argv, &argc, max_args, "-T");
        add_arg(argv, &argc, max_args, g_cfg.token);
    }
    if (g_cfg.enable_ws) add_arg(argv, &argc, max_args, "-w");
    if (g_cfg.enable_gaming) add_arg(argv, &argc, max_args, "-G");
    if (g_cfg.relay_stance >= 0 && g_cfg.relay_stance <= 3 && g_cfg.relay_stance != 1) {
        snprintf(buf, sizeof(buf), "%d", g_cfg.relay_stance);
        add_arg(argv, &argc, max_args, "-Z");
        add_arg(argv, &argc, max_args, buf);
    }
#endif

    if (g_cfg.mac[0] != '\0') {
        add_arg(argv, &argc, max_args, "-m");
        add_arg(argv, &argc, max_args, g_cfg.mac);
    }
    if (g_cfg.mtu > 0) {
        snprintf(buf, sizeof(buf), "%d", g_cfg.mtu);
        add_arg(argv, &argc, max_args, "-M");
        add_arg(argv, &argc, max_args, buf);
    }
    if (g_cfg.enable_multicast) add_arg(argv, &argc, max_args, "-E");
    if (g_cfg.enable_routing) add_arg(argv, &argc, max_args, "-r");

    n2n_ohos_log(2, "[AndroidNative] edge 内核线程启动");
    n2n_ohos_report_state("connected", g_cfg.supernode);

    int rc = n2n_edge_main(argc, argv);
    free_args(argv, argc);

    pthread_mutex_lock(&g_runner_lock);
    g_is_running = 0;
    if (g_wake_pipe[0] >= 0) { close(g_wake_pipe[0]); g_wake_pipe[0] = -1; }
    if (g_wake_pipe[1] >= 0) { close(g_wake_pipe[1]); g_wake_pipe[1] = -1; }
    pthread_mutex_unlock(&g_runner_lock);

    if (rc == 0) {
        n2n_ohos_report_state("disconnected", "edge 已停止");
    } else {
        snprintf(buf, sizeof(buf), "edge 异常退出，错误码=%d", rc);
        n2n_ohos_report_state("error", buf);
    }
    return NULL;
}

int n2n_ohos_start(const n2n_ohos_config_t *cfg) {
    if (!cfg || cfg->tun_fd < 0 || cfg->community[0] == '\0' || cfg->supernode[0] == '\0') {
        return -1;
    }
    pthread_mutex_lock(&g_runner_lock);
    if (g_is_running) {
        pthread_mutex_unlock(&g_runner_lock);
        return 0;
    }
    memset(&g_stats, 0, sizeof(g_stats));
    memcpy(&g_cfg, cfg, sizeof(g_cfg));
    if (pipe(g_wake_pipe) != 0) {
        g_wake_pipe[0] = -1;
        g_wake_pipe[1] = -1;
    } else {
        fcntl(g_wake_pipe[0], F_SETFL, O_NONBLOCK);
        fcntl(g_wake_pipe[1], F_SETFL, O_NONBLOCK);
    }
    g_is_running = 1;
    int rc = pthread_create(&g_edge_thread, NULL, edge_thread_entry, NULL);
    if (rc != 0) {
        g_is_running = 0;
        pthread_mutex_unlock(&g_runner_lock);
        return -1;
    }
    g_thread_started = 1;
    pthread_mutex_unlock(&g_runner_lock);
    return 0;
}

void n2n_ohos_stop(void) {
    pthread_mutex_lock(&g_runner_lock);
    g_is_running = 0;
    if (g_wake_pipe[1] >= 0) {
        const char ch = 'q';
        (void)write(g_wake_pipe[1], &ch, 1);
    }
    if (g_thread_started) {
        pthread_t th = g_edge_thread;
        g_thread_started = 0;
        pthread_mutex_unlock(&g_runner_lock);
        pthread_detach(th);
        return;
    }
    pthread_mutex_unlock(&g_runner_lock);
}
