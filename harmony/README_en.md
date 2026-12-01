# ServerShell
[简体中文](README.md) | English | [日本語](README_ja.md)

<h2 align="center">ServerShell</h2>

<div align="center">
  <a href="https://qm.qq.com/q/qZ4Gk1han0"><img alt="qq" src="https://img.shields.io/badge/QQ-群-pink"></a>
  <a href="https://afdian.com/a/OJingJing"><img alt="donate" src="https://img.shields.io/badge/捐赠-我-pink"></a>
</div>

ServerShell is a native HarmonyOS NEXT port of [ServerBox](https://github.com/lollipopkit/flutter_server_box).
It keeps ServerBox's server management capabilities: the UI and business layer are rewritten in ArkTS / ArkUI,
while SSH, SFTP and remote desktop protocols live in a Rust crate that is cross-compiled to a `.so` and
exposed to ArkTS through a NAPI bridge.

- App name: `ServerShell`
- Bundle name: `top.nanxu.servershell`
- Model version: `5.0.0`, `compatibleSdkVersion` 6.1.1(24), `targetSdkVersion` 26.0.0

## Screenshots

| Server list | Live monitor | SSH terminal |
|---|---|---|
| <img src="docs/screenshots/01-servers.jpg" width="240" alt="Server list"> | <img src="docs/screenshots/02-monitor.jpg" width="240" alt="Live monitor"> | <img src="docs/screenshots/03-terminal.jpg" width="240" alt="SSH terminal"> |

| Files (SFTP) | Docker containers | Appearance |
|---|---|---|
| <img src="docs/screenshots/04-files.jpg" width="240" alt="Files over SFTP"> | <img src="docs/screenshots/05-docker.jpg" width="240" alt="Docker containers"> | <img src="docs/screenshots/06-appearance.jpg" width="240" alt="Appearance settings"> |

| Theme store · fonts | Theme store · background | App settings |
|---|---|---|
| <img src="docs/screenshots/07-theme-fonts.jpg" width="240" alt="Theme store fonts"> | <img src="docs/screenshots/08-theme-background.jpg" width="240" alt="Theme store background"> | <img src="docs/screenshots/09-settings.jpg" width="240" alt="App settings"> |

## Features

| Module | Description |
|---|---|
| Server management | Create, edit and delete servers, grouping, status cards (home-screen FormAbility) |
| SSH terminal | Multi-session terminal, ANSI parsing, key bindings, sudo prompts, keep-alive |
| SFTP / files | Directory browsing, upload and download, rename, delete, in-place edit |
| Monitoring | CPU / memory / disk / network sampling with sparkline charts |
| Containers | Docker container and image listing, start/stop, logs |
| Remote desktop | RDP (IronRDP) and VNC rendering |
| Toolbox | Port forwarding, firewall, storage, cron jobs, shared directories |
| Themes and fonts | Theme store, icon packs, font library, theme cloud sync |
| Others | Localization, QR-code sharing, biometric unlock, background keep-alive |

## Repository layout

```
harmony/                  HarmonyOS port (this directory)
AppScope/                 Application-level configuration and icons
entry/                    Main module (ArkTS + NAPI C++ + resources)
  src/main/ets/           ArkTS business code
    entryability/         App and form abilities
    model/ net/ store/    Data models, network probing, global state
    service/              SSH / SFTP / RDP / VNC / theme / i18n capabilities
    util/ view/ pages/    Utilities, components and pages
    formwidget/           Home-screen widget UI
  src/main/cpp/           NAPI bridge (dlopen loads libsbm_ssh.so)
  src/main/resources/     Localization, fonts, icon packs, theme store data
crates/sbm_ssh/           Rust core (russh + IronRDP + VNC, exported as C ABI)
docs/screenshots/         README screenshots
scripts/                  Rust cross-compilation scripts
../third_party/ironrdp/   IronRDP dependency (git submodule at the repository root, shared with upstream)
```

## Build

Run the commands below from the `harmony/` directory.

### 1. Prerequisites

- DevEco Studio with HarmonyOS SDK 6.1.1(24) or newer
- Rust stable with the `aarch64-unknown-linux-ohos` and `x86_64-unknown-linux-ohos` targets
- OHOS NDK (bundled with DevEco Studio), exported as `OHOS_NATIVE_HOME` or `DEVECO_STUDIO_HOME`

### 2. Fetch the submodule and dependencies

```bash
git submodule update --init --recursive
ohpm install
```

### 3. Build the Rust core

```bash
cp crates/sbm_ssh/.cargo/config.toml.example crates/sbm_ssh/.cargo/config.toml
powershell -ExecutionPolicy Bypass -File scripts/build_rust_ohos.ps1
```

The script cross-compiles with the linker and ar configured in `.cargo/config.toml`, then copies
`libsbm_ssh.so` into `entry/libs/arm64-v8a/` and `entry/libs/x86_64/` (that directory is not tracked).

### 4. Build the HAP

Open the project in DevEco Studio and run `assembleHap`, or invoke the hvigor task from the command line.

## Third-party components

| Component | Location | License |
|---|---|---|
| IronRDP | `third_party/ironrdp` (submodule at repo root, branch `serverbox`) | MIT / Apache-2.0 |
| xterm.js | `entry/src/main/resources/rawfile/xterm` | MIT |
| qrcode.js | `entry/src/main/resources/rawfile/qrcode` | MIT |
| Noto Serif SC | `entry/src/main/resources/rawfile/fonts/NotoSerifSC-Regular.ttf` | SIL OFL 1.1 |
| Icon packs / theme data | `entry/src/main/resources/rawfile/store` | See each `manifest.toml` |

## License

This project is a port of ServerBox. The upstream project is distributed under the
**GNU Affero General Public License v3.0**, and this repository uses the same license.
The full text is in [LICENSE](../LICENSE) (`entry/src/main/resources/rawfile/agpl.txt` is the copy shipped with the app).

Redistribution and derivative works must follow the AGPL-3.0 terms: when you distribute a modified version
you must provide the complete corresponding source, and when you offer the software over a network you must
offer its users a way to obtain that source. Licenses of third-party components are listed in the table above
and in the license files inside their own directories.
