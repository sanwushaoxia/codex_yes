# Codex CLI 自动审批

在目标项目目录运行启动器。它会为本次启动启用 Codex 的 Auto-review，并沿用当前环境的沙箱和审批策略。需要你回答的具体问题仍会显示在交互界面里。

```sh
sh /home/wyh/Code/output/codex_yes/codex-yes.sh
```

也可以传入初始任务，或恢复已有会话。

```sh
sh /home/wyh/Code/output/codex_yes/codex-yes.sh '运行项目测试并总结结果'
sh /home/wyh/Code/output/codex_yes/codex-yes.sh resume --last
```

Auto-review 需要当前 Codex 版本和组织策略允许，并且现有审批策略会发起交互审批，例如 `on-request`。审查器会按请求作出决定。需要本人授权的请求仍需手动确认。参见 [Codex Auto-review 文档](https://learn.chatgpt.com/docs/sandboxing/auto-review)。

如果你正在使用 Codex 桌面端，在输入框下方的权限菜单里选择 **Approve for me（替我审批）** 即可启用同一机制。参见 [Codex 权限模式](https://learn.chatgpt.com/docs/permission-modes)。
