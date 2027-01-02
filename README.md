# Codex CLI 自动审批

在目标项目目录运行启动器即可启动 Codex。启动器会传入 `--dangerously-bypass-approvals-and-sandbox`：

- 命令审批策略为 `never`，无需人工批准命令
- 文件系统与网络使用 Full Access

**极其危险**，只在受信仓库或一次性容器里使用。需要审查而不想被频繁打断时，用 `codex --approve-for-me`（Auto-review）而不是这个启动器，参见 [Codex Auto-review 文档](https://learn.chatgpt.com/docs/sandboxing/auto-review)。

## Linux / macOS

```sh
sh codex-yes.sh
sh codex-yes.sh --
sh codex-yes.sh '运行项目测试并总结结果'
sh codex-yes.sh resume SESSION_ID
```

无参数启动会执行 `resume --last`，默认只查找当前目录最近的交互式会话。没有匹配时，Codex 会开启新会话。要继续由 `codex exec` 创建的会话，可指定 `resume SESSION_ID`，或用 `resume --last --include-non-interactive` 将非交互式会话纳入查找范围。想直接开启新会话时，传入 `--` 或初始提示词。

本地启动时脚本使用 `--no-daemon`，避免复用共享服务中已加载的会话。**在此进程内用 `/resume` 切换到旧会话，也会覆盖它原有的审批和沙箱限制。** 需要保留限制时，请使用普通 `codex`。连接 `--remote` 时，脚本不追加本地服务选项和下面的两项配置覆盖。

脚本默认调用 `$HOME/.local/bin/codex`。安装路径不同时，可以修改脚本里的 `codex` 变量。

## Windows

启动器依次查找 npm 包内的原生程序、`%USERPROFILE%\.local\bin\codex.exe`、`%LOCALAPPDATA%\Programs\codex\codex.exe` 和 PATH 中的 `codex.exe`，最后尝试 `codex` 命令。

`codex-yes.ps1` 同样传入免审批参数，另外因为办公网直连 OpenAI 被丢包，默认把出站流量接入内网隧道的代理链：

```
codex -> HTTP 127.0.0.1:18889 -> SOCKS5 127.0.0.1:1080 -> 隧道
```

```powershell
powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1
powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 --
powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 exec "运行项目测试并总结结果"
powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 resume SESSION_ID
powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 -m gpt-6.2-sol
```

无参数启动执行 `resume --last`，与 Linux 版一致：当前目录有交互式历史时接着最近一次对话，没有匹配时 Codex 直接开启新会话。想强制新会话时传 `--`，或直接给初始提示词。要继续 `codex exec` 创建的会话，用 `resume SESSION_ID` 或 `resume --last --include-non-interactive`。

`resume --last` 只按当前目录过滤。在别的目录启动会看不到这里的会话，`--all` 可解除目录过滤。

封装自有的两个参数：

| 参数 | 作用 |
|---|---|
| `-NoProxy` | 不设代理，直连运行 |
| `-Proxy <URL>` | 覆盖代理地址，默认 `http://127.0.0.1:18889`；也可用环境变量 `CODEX_PROXY` |

其余参数原样转发给 codex。注意 `-s/--sandbox`、`-a/--ask-for-approval`、`--approve-for-me` 会被封装的强制配置覆盖，封装会在传入时给出提示。

默认代理下启动本地交互界面时，启动器检查 1080 和 18889。缺少监听时会触发已有的 `RustDesk-Intranet-Tunnel` 计划任务，每次最多等待 45 秒。请保持本套件的 PAC 已启用。

使用原生 codex.exe 时，启动器会先通过独立的 app-server 调用只读 `account/read`，每次最多等待 15 秒。路由超时或连接失败时分别等 2 秒、4 秒再试，总共最多 3 次。预检会增加启动时间，正式界面仍会自行读取账户。不会重放提示词或命令。`exec`、自定义代理、直连和远程会话不触发上述修复。

## 为什么要额外传 -c 和 --no-daemon

Windows 启动器在本地交互模式下添加 `--no-daemon`，避免复用已加载会话的共享服务。`exec` 等非交互子命令不添加此选项。

审批策略和网络权限彼此独立。`approval_policy=never` 表示执行受阻时不会请求审批。`workspace-write` 沙箱默认限制网络，因此可能同时出现 `network_access=restricted` 和 `approval_policy=never`。

在 Codex CLI 0.179.0 上实测，仅传 `--dangerously-bypass-approvals-and-sandbox` 时，从命令行指定 `resume SESSION_ID` 可以获得完整访问，但进入界面后用 `/resume` 切换会话会沿用目标会话保存的限制。因此两个启动器在本地启动时都额外传入以下配置。

```
-c approval_policy=never
-c sandbox_mode=danger-full-access
```

更新脚本后，退出已经运行的旧进程，在目标项目目录重新运行 `sh /path/to/codex-yes.sh resume SESSION_ID`。用 `/status` 查看 Configuration 页，确认权限为 Full Access 或 YOLO mode。完整访问会解除 Codex 的文件系统和网络沙箱限制，主机自身的网络策略仍然有效。
