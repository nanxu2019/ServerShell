简体中文 | [English](README_en.md) | [日本語](README_ja.md)

<h2 align="center">ServerShell</h2>

<div align="center">
  <a href="https://qm.qq.com/q/qZ4Gk1han0"><img alt="qq" src="https://img.shields.io/badge/QQ-群-pink"></a>
  <a href="https://afdian.com/a/OJingJing"><img alt="donate" src="https://img.shields.io/badge/捐赠-我-pink"></a>
</div>

ServerShell 是 [ServerBox](https://github.com/lollipopkit/flutter_server_box) 的 HarmonyOS NEXT 原生移植版本，
沿用 ServerBox 的服务器管理能力，界面与业务层以 ArkTS / ArkUI 重写，SSH、SFTP、远程桌面等底层协议
由 Rust crate 交叉编译为 `.so`，通过 NAPI 桥供 ArkTS 调用。

- 应用名：`ServerShell`
- 包名：`top.nanxu.servershell`
- 模型版本：`5.0.0`，`compatibleSdkVersion` 6.1.1(24)，`targetSdkVersion` 26.0.0
- 移植版代码：[`harmony/`](harmony/)

## 效果图

| 服务器列表 | 实时监控 | SSH 终端 |
|---|---|---|
| <img src="harmony/docs/screenshots/01-servers.jpg" width="240" alt="服务器列表"> | <img src="harmony/docs/screenshots/02-monitor.jpg" width="240" alt="实时监控"> | <img src="harmony/docs/screenshots/03-terminal.jpg" width="240" alt="SSH 终端"> |

| 文件管理（SFTP） | Docker 容器 | 外观设置 |
|---|---|---|
| <img src="harmony/docs/screenshots/04-files.jpg" width="240" alt="文件管理"> | <img src="harmony/docs/screenshots/05-docker.jpg" width="240" alt="Docker 容器"> | <img src="harmony/docs/screenshots/06-appearance.jpg" width="240" alt="外观设置"> |

| 主题商店 · 字体 | 主题商店 · 背景 | 应用设置 |
|---|---|---|
| <img src="harmony/docs/screenshots/07-theme-fonts.jpg" width="240" alt="主题商店-字体"> | <img src="harmony/docs/screenshots/08-theme-background.jpg" width="240" alt="主题商店-背景"> | <img src="harmony/docs/screenshots/09-settings.jpg" width="240" alt="应用设置"> |

## 功能概览

| 模块 | 说明 |
|---|---|
| 服务器管理 | 服务器增删改查、分组、状态卡片（桌面卡片 FormAbility） |
| SSH 终端 | 多会话终端、ANSI 解析、快捷键绑定、sudo 交互、保活 |
| SFTP / 文件 | 目录浏览、上传下载、重命名、删除、编辑 |
| 状态监控 | CPU / 内存 / 磁盘 / 网络采样与折线图 |
| 容器 | Docker 容器与镜像列表、启停、日志 |
| 远程桌面 | RDP（IronRDP）、VNC 画面渲染 |
| 工具箱 | 端口转发、防火墙、存储、定时任务、共享目录 |
| 主题与字体 | 主题商店、图标包、字体库、主题云同步 |
| 其它 | 多语言、二维码分享、生物识别解锁、后台保活 |

## 仓库结构

```
harmony/                   HarmonyOS NEXT 移植版
  AppScope/                应用级配置与图标
  entry/                   主模块（ArkTS + NAPI C++ + 资源）
    src/main/ets/          ArkTS 业务代码
      entryability/        应用与卡片 Ability
      model/ net/ store/   数据模型、网络探测、全局状态
      service/             SSH / SFTP / RDP / VNC / 主题 / 国际化等能力
      util/ view/ pages/   工具函数、组件与页面
      formwidget/          桌面卡片 UI
    src/main/cpp/          NAPI 桥（dlopen 加载 libsbm_ssh.so）
    src/main/resources/    多语言、字体、图标包、主题商店数据
  crates/sbm_ssh/          Rust 内核（russh + IronRDP + VNC，导出 C ABI）
  scripts/                 Rust 交叉编译脚本
  docs/screenshots/        README 效果图
lib/ android/ ios/ linux/  上游 ServerBox 的 Flutter 工程（保持上游原样）
macos/ windows/ packages/
third_party/ironrdp/       IronRDP 依赖（git submodule，移植版与上游共用）
```

## 构建

以下命令均在 `harmony/` 目录下执行。

### 1. 环境

- DevEco Studio（含 HarmonyOS SDK 6.1.1(24) 及以上）
- Rust stable 与 `aarch64-unknown-linux-ohos` / `x86_64-unknown-linux-ohos` 目标
- OHOS NDK（DevEco Studio 自带，路径写入 `OHOS_NATIVE_HOME` 或 `DEVECO_STUDIO_HOME`）

### 2. 取子模块与依赖

```bash
git submodule update --init --recursive
cd harmony
ohpm install
```

### 3. 编译 Rust 内核

```bash
cp crates/sbm_ssh/.cargo/config.toml.example crates/sbm_ssh/.cargo/config.toml
powershell -ExecutionPolicy Bypass -File scripts/build_rust_ohos.ps1
```

脚本按 `.cargo/config.toml` 中的 linker / ar 交叉编译，并把 `libsbm_ssh.so` 复制到
`entry/libs/arm64-v8a/` 与 `entry/libs/x86_64/`（该目录不入库）。

### 4. 编译 HAP

在 DevEco Studio 中打开 `harmony/` 工程执行 `assembleHap`，或使用命令行 hvigor 任务。

## 上游 Flutter 工程

本仓库 fork 自 [lollipopkit/flutter_server_box](https://github.com/lollipopkit/flutter_server_box)，
`main` 分支上除本页与 `harmony/` 外，其余目录均为上游原样保留的 Flutter 工程，可正常按上游方式构建，
其说明见 [README_flutter.md](README_flutter.md)（[中文](README_zh_flutter.md)）。

## 第三方组件

| 组件 | 位置 | 许可 |
|---|---|---|
| IronRDP | `third_party/ironrdp`（git submodule，分支 `serverbox`） | MIT / Apache-2.0 |
| xterm.js | `harmony/entry/src/main/resources/rawfile/xterm` | MIT |
| qrcode.js | `harmony/entry/src/main/resources/rawfile/qrcode` | MIT |
| Noto Serif SC | `harmony/entry/src/main/resources/rawfile/fonts/NotoSerifSC-Regular.ttf` | SIL OFL 1.1 |
| 图标包 / 主题数据 | `harmony/entry/src/main/resources/rawfile/store` | 见各 `manifest.toml` |

## 许可

本项目移植自 ServerBox，上游以 **GNU Affero General Public License v3.0** 分发，本仓库沿用同一许可，
全文见 [LICENSE](LICENSE)（`harmony/entry/src/main/resources/rawfile/agpl.txt` 为随应用分发的副本）。

二次分发与衍生作品需遵循 AGPL-3.0 的相应条款：分发修改版本时须提供完整对应源码，通过网络提供服务时
须向使用者提供获取源码的途径。第三方组件的许可见上表与各自目录内的许可文件。
