# n2nbox Cross-Platform (Flutter ≤ 3.24)

基于 **Flutter 3.24.5**（**Dart 3.5.4**）开发的轻量级 `n2nbox` 跨端组网客户端，覆盖 **Android、Windows、macOS、Linux** 四端，界面风格参考鸿蒙版 `n2nbox`。

## 内核来源

后续原生内核构建通过 GitHub Actions 从以下源端仓库拉取：

- **v26（n2n6 双栈）**：`https://github.com/sinnerliu/n2n6`（分支/标签：`lucktu_2.3_7.8`）
- **v2（cnn2n v2.8.2）**：`https://github.com/lucktu/cnn2n`（分支/标签：`v2.8.2_r558_7e32ff0`）

## 版本约束

- `Flutter`: `>=3.22.0 <3.25.0`（CI 锁定 `3.24.5`）
- `Dart`: `>=3.4.0 <3.6.0`
- 禁止使用 Flutter 3.27+ / Dart 3.6+ 语法（如 `Color.withValues`、`Row(spacing:)`、数字分隔符等）。

## 主要功能（阶段 1）

- **四端自适应布局**：窄屏（Android）使用底部 4-Tab 导航栏；宽屏（Windows / macOS / Linux）使用左侧固定侧边栏 + 多列响应式卡片网格。
- **仪表盘**：实时网速趋势折线图（上传/下载）、流量统计比例条、在线设备统计、当前配置与内核/加密徽章、虚拟 IP、中心节点与运行时长、连接/停止主按钮、关于弹窗。
- **设备列表**：兼容解析 `v26`（端口 `5664`）与 `v2`（端口 `5644`）管理输出，置顶中心/兄弟节点，区分 `P2P 直连` 与 `PsP 中继`。
- **日志终端**：深色等宽终端框，自动滚底与手动上滑暂停，环形缓冲上限 2000 条，支持一键复制与清空。
- **配置管理**：支持多配置新增/编辑/复制/删除、单选激活、`v26`/`v2` 动态表单字段，以及本仓库四端互通的 **JSON 格式**（`schemaVersion: 1`）单条/批量导入导出。
- **桌面端绿色便携模式**：
  - **Android**：使用系统应用存储（`shared_preferences`）。
  - **Windows / Linux**：配置与选中项保存在可执行文件同级的 `config/profiles.json`。
  - **macOS**：配置保存在 `.app` 包所在上级目录的 `config/profiles.json`（便于直接备份或替换升级；若所在目录只读则自动回退到系统偏好存储）。
- **GitHub Actions 四端编译**：推送代码或手动触发即可构建 Android APK、Windows x64、macOS、Linux x64 产物，并自动拉取双内核源码供后续原生编译扩展。

## 本地/CI 说明

本仓库采用统一 GitHub Actions 流水线 `.github/workflows/build.yml` 编译；首次在 CI 中会自动基于 Flutter `3.24.5` 补齐缺失的 `android/`、`windows/`、`macos/`、`linux/` 平台模板目录，避免本地环境缺失或模板版本不一致。
