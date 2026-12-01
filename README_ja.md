[简体中文](README.md) | [English](README_en.md) | 日本語

<h2 align="center">ServerShell</h2>

<div align="center">
  <a href="https://qm.qq.com/q/qZ4Gk1han0"><img alt="qq" src="https://img.shields.io/badge/QQ-群-pink"></a>
  <a href="https://afdian.com/a/OJingJing"><img alt="donate" src="https://img.shields.io/badge/捐赠-我-pink"></a>
</div>

ServerShell は、[ServerBox](https://github.com/lollipopkit/flutter_server_box) を HarmonyOS NEXT 向けに
ネイティブ移植したものです。ServerBox のサーバー管理機能を引き継ぎ、UI とビジネスロジックは ArkTS / ArkUI で
書き直し、SSH・SFTP・リモートデスクトップの各プロトコルは Rust クレートとして実装して `.so` にクロスコンパイルし、
NAPI ブリッジ経由で ArkTS から呼び出しています。

- アプリ名：`ServerShell`
- バンドル名：`top.nanxu.servershell`
- モデルバージョン：`5.0.0`、`compatibleSdkVersion` 6.1.1(24)、`targetSdkVersion` 26.0.0
- 移植版のソース：[`harmony/`](harmony/)

## スクリーンショット

| サーバー一覧 | リアルタイム監視 | SSH ターミナル |
|---|---|---|
| <img src="harmony/docs/screenshots/01-servers.jpg" width="240" alt="サーバー一覧"> | <img src="harmony/docs/screenshots/02-monitor.jpg" width="240" alt="リアルタイム監視"> | <img src="harmony/docs/screenshots/03-terminal.jpg" width="240" alt="SSH ターミナル"> |

| ファイル管理（SFTP） | Docker コンテナ | 外観設定 |
|---|---|---|
| <img src="harmony/docs/screenshots/04-files.jpg" width="240" alt="ファイル管理"> | <img src="harmony/docs/screenshots/05-docker.jpg" width="240" alt="Docker コンテナ"> | <img src="harmony/docs/screenshots/06-appearance.jpg" width="240" alt="外観設定"> |

| テーマストア · フォント | テーマストア · 背景 | アプリ設定 |
|---|---|---|
| <img src="harmony/docs/screenshots/07-theme-fonts.jpg" width="240" alt="テーマストア・フォント"> | <img src="harmony/docs/screenshots/08-theme-background.jpg" width="240" alt="テーマストア・背景"> | <img src="harmony/docs/screenshots/09-settings.jpg" width="240" alt="アプリ設定"> |

## 機能一覧

| モジュール | 内容 |
|---|---|
| サーバー管理 | サーバーの追加・編集・削除、グループ化、ステータスカード（ホーム画面ウィジェット FormAbility） |
| SSH ターミナル | マルチセッション、ANSI パース、キーバインド、sudo 入力支援、キープアライブ |
| SFTP / ファイル | ディレクトリ閲覧、アップロード・ダウンロード、名前変更、削除、その場での編集 |
| 状態監視 | CPU / メモリ / ディスク / ネットワークのサンプリングとスパークライン表示 |
| コンテナ | Docker コンテナ・イメージの一覧、起動・停止、ログ表示 |
| リモートデスクトップ | RDP（IronRDP）と VNC の画面描画 |
| ツールボックス | ポートフォワーディング、ファイアウォール、ストレージ、cron、共有ディレクトリ |
| テーマとフォント | テーマストア、アイコンパック、フォントライブラリ、テーマのクラウド同期 |
| その他 | 多言語、QR コード共有、生体認証ロック解除、バックグラウンド常駐 |

## リポジトリ構成

```
harmony/                  HarmonyOS NEXT 移植版
  AppScope/               アプリ全体の設定とアイコン
  entry/                  メインモジュール（ArkTS + NAPI C++ + リソース）
    src/main/ets/         ArkTS のビジネスコード
      entryability/       アプリ／ウィジェットの Ability
      model/ net/ store/  データモデル、ネットワーク診断、グローバル状態
      service/            SSH / SFTP / RDP / VNC / テーマ / 多言語などの機能
      util/ view/ pages/  ユーティリティ、コンポーネント、ページ
      formwidget/         ホーム画面ウィジェットの UI
    src/main/cpp/         NAPI ブリッジ（dlopen で libsbm_ssh.so を読み込み）
    src/main/resources/   多言語リソース、フォント、アイコンパック、テーマストアのデータ
  crates/sbm_ssh/         Rust コア（russh + IronRDP + VNC、C ABI でエクスポート）
  scripts/                Rust クロスコンパイル用スクリプト
  docs/screenshots/       README 用スクリーンショット
lib/ android/ ios/ linux/ 上流 ServerBox の Flutter プロジェクト（上流のまま）
macos/ windows/ packages/
third_party/ironrdp/      IronRDP 依存（git submodule、移植版と上流で共用）
```

## ビルド

以下のコマンドは `harmony/` ディレクトリで実行してください。

### 1. 環境

- DevEco Studio（HarmonyOS SDK 6.1.1(24) 以上）
- Rust stable と `aarch64-unknown-linux-ohos` / `x86_64-unknown-linux-ohos` ターゲット
- OHOS NDK（DevEco Studio に同梱）。`OHOS_NATIVE_HOME` または `DEVECO_STUDIO_HOME` に設定してください

### 2. サブモジュールと依存関係の取得

```bash
git submodule update --init --recursive
cd harmony
ohpm install
```

### 3. Rust コアのビルド

```bash
cp crates/sbm_ssh/.cargo/config.toml.example crates/sbm_ssh/.cargo/config.toml
powershell -ExecutionPolicy Bypass -File scripts/build_rust_ohos.ps1
```

スクリプトは `.cargo/config.toml` に設定された linker / ar でクロスコンパイルし、`libsbm_ssh.so` を
`entry/libs/arm64-v8a/` と `entry/libs/x86_64/` にコピーします（このディレクトリはリポジトリに含まれません）。

### 4. HAP のビルド

DevEco Studio で `harmony/` を開いて `assembleHap` を実行するか、コマンドラインから hvigor タスクを実行します。

## 上流の Flutter プロジェクト

本リポジトリは [lollipopkit/flutter_server_box](https://github.com/lollipopkit/flutter_server_box) の fork です。
`main` 上の本ページと `harmony/` 以外のディレクトリは上流の Flutter プロジェクトをそのまま保持しており、
上流の手順でビルドできます。詳細は [README_flutter.md](README_flutter.md) を参照してください。

## サードパーティコンポーネント

| コンポーネント | 場所 | ライセンス |
|---|---|---|
| IronRDP | `third_party/ironrdp`（git submodule、ブランチ `serverbox`） | MIT / Apache-2.0 |
| xterm.js | `harmony/entry/src/main/resources/rawfile/xterm` | MIT |
| qrcode.js | `harmony/entry/src/main/resources/rawfile/qrcode` | MIT |
| Noto Serif SC | `harmony/entry/src/main/resources/rawfile/fonts/NotoSerifSC-Regular.ttf` | SIL OFL 1.1 |
| アイコンパック / テーマデータ | `harmony/entry/src/main/resources/rawfile/store` | 各 `manifest.toml` を参照 |

## ライセンス

本プロジェクトは ServerBox の移植版です。上流プロジェクトは **GNU Affero General Public License v3.0** で
配布されており、本リポジトリも同じライセンスを採用します。全文は [LICENSE](LICENSE) を参照してください
（`harmony/entry/src/main/resources/rawfile/agpl.txt` はアプリに同梱される副本です）。

再配布および派生作品は AGPL-3.0 の条件に従う必要があります。改変版を配布する場合は完全な対応ソースを提供し、
ネットワーク経由でサービスを提供する場合は利用者がソースを取得できる手段を用意してください。
サードパーティコンポーネントのライセンスは上表および各ディレクトリ内のライセンスファイルを参照してください。
