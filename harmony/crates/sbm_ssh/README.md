# sbm_ssh — HarmonyOS SSH 内核

纯 Rust SSH 客户端内核（russh），以 C ABI 导出，由 `entry/src/main/cpp` 的 NAPI 桥
在运行期 `dlopen` 加载，供 ArkTS 终端页调用。

## 构建（Windows 宿主 → aarch64-unknown-linux-ohos）

前置：Rust stable + `aarch64-unknown-linux-ohos` 目标（已自带 std）；宿主编译
proc-macro/build script 需要链接器，Windows 上推荐 GNU 宿主工具链：

```powershell
rustup toolchain install stable-x86_64-pc-windows-gnu --profile minimal
rustup target add aarch64-unknown-linux-ohos --toolchain stable-x86_64-pc-windows-gnu
```

编译（在 `crates/sbm_ssh` 目录）：

```powershell
cargo +stable-x86_64-pc-windows-gnu build --release --target aarch64-unknown-linux-ohos
```

产物复制到应用模块：

```powershell
Copy-Item target\aarch64-unknown-linux-ohos\release\libsbm_ssh.so `
  ..\..\entry\libs\arm64-v8a\libsbm_ssh.so -Force
```

随后重新执行 hvigor `assembleHap`，`libsbm_ssh.so` 会随 HAP 的 `libs/arm64-v8a/` 打包。

## C ABI

| 符号 | 说明 |
|---|---|
| `sbm_ssh_connect(host, port, user, pwd, cols, rows) -> i64` | 建立会话，返回 ID（<0 失败） |
| `sbm_ssh_write(id, ptr, len) -> i32` | 写入按键字节 |
| `sbm_ssh_read(id, buf, cap) -> i32` | 非阻塞读取输出 |
| `sbm_ssh_resize(id, cols, rows) -> i32` | 调整 PTY 尺寸 |
| `sbm_ssh_state(id) -> i32` | 0 初始化 / 1 TCP / 2 握手 / 3 认证 / 4 就绪 / 5 关闭 / 6 错误 |
| `sbm_ssh_last_error(id, buf, cap) -> i32` | 最近错误描述 |
| `sbm_ssh_close(id)` | 关闭并释放 |

## 已知限制

- 仅密码认证（私钥认证待接入 HUKS）
- Host key 首次信任策略（`check_server_key` 恒 true），待改为指纹持久化
- 输出队列上限 4MB（超出丢弃最旧数据，防内存膨胀）
