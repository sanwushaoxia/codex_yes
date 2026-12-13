# Codex CLI 自动审批

在目标项目目录运行启动器即可启动 Codex。启动器会传入 `--dangerously-bypass-approvals-and-sandbox`：

- 不再有任何人工审批提示
- 不启用 Guardian / Auto-review 审查
- 不启用沙箱（文件系统与网络均不受限）

**极其危险**，只在受信仓库或一次性容器里使用。需要审查而不想被频繁打断时，用 `codex --approve-for-me`（Auto-review）而不是这个启动器，参见 [Codex Auto-review 文档](https://learn.chatgpt.com/docs/sandboxing/auto-review)。

## Linux / macOS

```sh
sh codex-yes.sh
sh codex-yes.sh '运行项目测试并总结结果'
sh codex-yes.sh resume --last
```

脚本要求 `codex` 位于 `$HOME/.local/bin/codex`，否则改脚本里的 `exec` 行。

## Windows

`codex-yes.ps1` 是等价封装，另外因为办公网直连 OpenAI 被丢包，默认把出站流量接入内网隧道的代理链：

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

其余参数原样转发给 codex。注意 `-s/--sandbox`、`-a/--ask-for-approval`、`--approve-for-me` 会被 bypass 覆盖（实测 bypass 优先），封装会在传入时给出提示。

代理端口未在监听时封装直接退出并提示先启隧道，避免你看到一堆连接超时才反应过来。隧道本身见 `vpn/rd-intra-tunnel.ps1`。
