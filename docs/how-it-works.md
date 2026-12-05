# 工作原理 / How it works

`install.ps1` 为当前账户设置定时任务。Windows 使用任务计划程序。Linux 和 macOS 的安装器使用 cron。

每次定时运行时，`keepalive.ps1` 调用已安装的官方 CLI 检查登录状态，并将检查结果写到本地。平台决定授权何时失效。如果 CLI 要求重新授权，请使用官方登录命令。

`status.ps1` 查看当前状态和调度信息。`tools/diagnose.ps1` 输出有限的登录状态字段，便于排障时分享。

---

`install.ps1` schedules work for the current account. Windows uses Task Scheduler. The Linux and macOS installer uses cron.

On a scheduled run, `keepalive.ps1` uses the installed official CLI to check sign-in state and records the outcome locally. The platform controls authorization expiry. If the CLI reports that reauthorization is required, use its official sign-in command.

`status.ps1` shows the current state and scheduler information. `tools/diagnose.ps1` prints a small set of login status fields for support.
