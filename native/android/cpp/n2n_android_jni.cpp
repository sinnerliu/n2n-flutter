#include <jni.h>
#include <cstring>
#include <string>

#include "n2n_runner.h"

static void copy_jstr(JNIEnv *env, jstring jstr, char *dst, size_t dst_size) {
    if (!dst || dst_size == 0) return;
    dst[0] = '\0';
    if (!jstr) return;
    const char *chars = env->GetStringUTFChars(jstr, nullptr);
    if (!chars) return;
    std::strncpy(dst, chars, dst_size - 1);
    dst[dst_size - 1] = '\0';
    env->ReleaseStringUTFChars(jstr, chars);
}

extern "C" JNIEXPORT jint JNICALL
Java_com_n2nbox_n2n_1flutter_NativeN2nBridge_nativeStart(
    JNIEnv *env,
    jobject /* thiz */,
    jint tunFd,
    jstring community,
    jstring key,
    jstring cipher,
    jstring supernode,
    jstring supernode2,
    jstring ipv4,
    jstring netmask,
    jstring ipv6,
    jstring defaultGw4,
    jstring defaultGw6,
    jstring customRoutes,
    jstring mac,
    jint ipFamily,
    jint localPort,
    jint traceLevel,
    jint mtu,
    jboolean enableMulticast,
    jboolean enableCompress,
    jboolean enableRouting,
    jboolean headerEncryption,
    jstring token,
    jboolean enableWs,
    jboolean enableGaming,
    jint relayStance) {

    n2n_ohos_config_t cfg;
    std::memset(&cfg, 0, sizeof(cfg));
    cfg.tun_fd = tunFd;
    copy_jstr(env, community, cfg.community, sizeof(cfg.community));
    copy_jstr(env, key, cfg.key, sizeof(cfg.key));
    copy_jstr(env, cipher, cfg.cipher, sizeof(cfg.cipher));
    copy_jstr(env, supernode, cfg.supernode, sizeof(cfg.supernode));
    copy_jstr(env, supernode2, cfg.supernode2, sizeof(cfg.supernode2));

    char ip_buf[64] = {0};
    char mask_buf[32] = {0};
    copy_jstr(env, ipv4, ip_buf, sizeof(ip_buf));
    copy_jstr(env, netmask, mask_buf, sizeof(mask_buf));
    if (ip_buf[0] != '\0' && std::strcmp(ip_buf, "dhcp") != 0 && std::strchr(ip_buf, '/') == nullptr) {
        int prefix = 24;
        if (mask_buf[0] != '\0') {
            int a = 0, b = 0, c = 0, d = 0;
            if (std::sscanf(mask_buf, "%d.%d.%d.%d", &a, &b, &c, &d) == 4) {
                unsigned int m = ((unsigned int)a << 24) | ((unsigned int)b << 16) |
                                 ((unsigned int)c << 8) | (unsigned int)d;
                prefix = 0;
                for (int bit = 31; bit >= 0; --bit) {
                    if (m & (1U << bit)) prefix++;
                    else break;
                }
            }
        }
        std::snprintf(cfg.ipv4, sizeof(cfg.ipv4), "%s/%d", ip_buf, prefix);
    } else {
        std::strncpy(cfg.ipv4, ip_buf, sizeof(cfg.ipv4) - 1);
    }

    copy_jstr(env, ipv6, cfg.ipv6, sizeof(cfg.ipv6));
    copy_jstr(env, defaultGw4, cfg.default_gw4, sizeof(cfg.default_gw4));
    copy_jstr(env, defaultGw6, cfg.default_gw6, sizeof(cfg.default_gw6));
    copy_jstr(env, customRoutes, cfg.routes, sizeof(cfg.routes));
    copy_jstr(env, mac, cfg.mac, sizeof(cfg.mac));
    copy_jstr(env, token, cfg.token, sizeof(cfg.token));

    cfg.ip_family = ipFamily;
    cfg.local_port = localPort;
    cfg.trace_level = traceLevel;
    cfg.mtu = mtu;
    cfg.enable_multicast = enableMulticast ? 1 : 0;
    cfg.enable_compress = enableCompress ? 1 : 0;
    cfg.enable_routing = enableRouting ? 1 : 0;
    cfg.header_encryption = headerEncryption ? 1 : 0;
    cfg.enable_ws = enableWs ? 1 : 0;
    cfg.enable_gaming = enableGaming ? 1 : 0;
    cfg.relay_stance = relayStance;

    return n2n_ohos_start(&cfg);
}

extern "C" JNIEXPORT void JNICALL
Java_com_n2nbox_n2n_1flutter_NativeN2nBridge_nativeStop(JNIEnv * /* env */, jobject /* thiz */) {
    n2n_ohos_stop();
}

extern "C" JNIEXPORT jlongArray JNICALL
Java_com_n2nbox_n2n_1flutter_NativeN2nBridge_nativeGetStats(JNIEnv *env, jobject /* thiz */) {
    n2n_ohos_stats_t st;
    n2n_ohos_get_stats(&st);
    jlongArray arr = env->NewLongArray(2);
    if (!arr) return nullptr;
    jlong vals[2] = { static_cast<jlong>(st.tx_bytes), static_cast<jlong>(st.rx_bytes) };
    env->SetLongArrayRegion(arr, 0, 2, vals);
    return arr;
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_n2nbox_n2n_1flutter_NativeN2nBridge_nativeQueryMgmt(JNIEnv *env, jobject /* thiz */) {
    char buf[16384];
    int n = n2n_ohos_query_mgmt(buf, sizeof(buf));
    if (n <= 0) {
        return env->NewStringUTF("");
    }
    return env->NewStringUTF(buf);
}
