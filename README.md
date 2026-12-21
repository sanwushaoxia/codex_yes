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

无参数启动会自动恢复当前目录最近的会话。没有可恢复的会话时，Codex 会开启新会话。想直接开启新会话时，传入 `--` 或初始提示词。

本地启动时脚本使用 `--no-daemon`，让启动和恢复会话时的权限设置由本次 Codex 进程应用。会话内的 `/resume` 会沿用目标会话保存的权限。如果旧会话使用手动审批，请退出后重新运行脚本。可在 `/status` 的 Configuration 页确认权限为 Full Access。

脚本默认调用 `$HOME/.local/bin/codex`。安装路径不同时，可以修改脚本里的 `codex` 变量。

## Windows

`codex-yes.ps1` 同样传入免审批参数，另外因为办公网直连 OpenAI 被丢包，默认把出站流量接入内网隧道的代理链：

```
codex -> HTTP 127.0.0.1:18889 -> SOCKS5 127.0.0.1:1080 -> 隧道
```

```powershell
powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1
powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 exec "运行项目测试并总结结果"
powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 resume --last
powershell -ExecutionPolicy Bypass -File .\codex-yes.ps1 -m gpt-6.2-sol
```

封装自有的两个参数：

| 参数 | 作用 |
|---|---|
| `-NoProxy` | 不设代理，直连运行 |
| `-Proxy <URL>` | 覆盖代理地址，默认 `http://127.0.0.1:18889`；也可用环境变量 `CODEX_PROXY` |

其余参数原样转发给 codex。注意 `-s/--sandbox`、`-a/--ask-for-approval`、`--approve-for-me` 会被封装的强制配置覆盖，封装会在传入时给出提示。

代理端口未在监听时封装直接退出并提示先启隧道，避免你看到一堆连接超时才反应过来。隧道本身见 `vpn/rd-intra-tunnel.ps1`。

## 为什么要额外传 -c

只传 `--dangerously-bypass-approvals-and-sandbox` 在 TUI 里可能不生效：在当前目录启动时，TUI 会接管上次保存的线程，而线程里存的 `approval_policy` / `sandbox_policy` 会被重新应用，压在命令行参数之上，表现就是依然弹审批提示。

因此封装额外传：

```
-c approval_policy="never"
-c sandbox_mode="danger-full-access"
```

实测 invocation 级的 `-c` 优先级高于线程存储的设置：resume 一个 `on-request` + `read-only` 的线程，输出变为 `approval: never` / `sandbox: danger-full-access`。代价是任何线程的既有权限设定都会被强制拉平到全放行，这也是本封装与 `codex-yes.sh` 行为不完全等价的地方。
