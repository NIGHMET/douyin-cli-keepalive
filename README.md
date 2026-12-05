# 扫码续航 / CLI Login Keepalive

一个社区维护的 PowerShell 工具，为 `douyin-open-cli` 定时检查登录状态，记录运行结果，并试验已登录会话在例行 CLI 调用下的表现。初次登录和授权仍由官方 CLI 完成。

抖音开放平台的 FAQ 说明登录凭据有效期为一天，续期能力仍在计划中。本项目的续航行为属于实验，现有验证只证明了所测配置中的任务运行情况，尚未证明能延长官方授权有效期。需要重新授权时，请按 CLI 提示扫码。本项目与抖音开放平台无隶属关系。[抖音开放平台 FAQ](https://developer.open-douyin.com/forum/synthesize/post/6b11b48ad8bbe09fad62690b)

## 快速开始

安装 `douyin-open-cli` 后，在 PowerShell 中运行以下命令。

```powershell
douyin-open-cli auth login
./scripts/install.ps1
./scripts/status.ps1
```

安装器默认每 4 小时安排一次任务。Windows 使用任务计划程序，优先选择 PowerShell 7，必要时使用 Windows PowerShell 5.1。Linux 和 macOS 的安装器使用 cron，需要系统提供并运行 cron，应在目标机器上验证实际调度。

- [安装与卸载](docs/setup.md)
- [工作原理](docs/how-it-works.md)
- [诊断输出示例](docs/sample-diagnose-output.txt)

## 状态和隐私

用 `./tools/diagnose.ps1` 查看适合排障的精简状态。输出为登录状态、已知凭据状态、到期时间和是否需要重新授权。提交问题时请用这份精简输出，并检查附带的日志或终端截图。登录数据、个人标识和运行日志应保留在本机。

---

A community-maintained PowerShell toolkit that schedules login-state checks for `douyin-open-cli`, records outcomes, and tests how a signed-in session behaves during periodic CLI calls. Initial sign-in and authorization use the official CLI.

Douyin Open Platform's FAQ gives the login credential a one-day lifetime and describes renewal as planned. Session maintenance is experimental. The verification performed so far covers task execution in the tested configuration. An extension of the platform's authorization lifetime has yet to be demonstrated. Follow the CLI's sign-in instructions when reauthorization is required. This community project is unaffiliated with Douyin Open Platform. [Douyin Open Platform FAQ](https://developer.open-douyin.com/forum/synthesize/post/6b11b48ad8bbe09fad62690b)

## Quick start

Install `douyin-open-cli`, then run the following in PowerShell.

```powershell
douyin-open-cli auth login
./scripts/install.ps1
./scripts/status.ps1
```

The installer's default interval is four hours. Windows uses Task Scheduler and prefers PowerShell 7, with Windows PowerShell 5.1 as a fallback. Linux and macOS use the installer's cron path, which requires an active cron service and validation on the target machine.

- [Install and uninstall](docs/setup.md)
- [How it works](docs/how-it-works.md)
- [Sample diagnosis](docs/sample-diagnose-output.txt)

## Status and privacy

Run `./tools/diagnose.ps1` for a concise support report. It shows sign-in state, the recognized credential status, the expiry time, and whether reauthorization is required. Use this report when filing an issue and check attached logs or screenshots. Keep local sign-in data, identifiers, and runtime logs on your machine.

## 许可 / License

[MIT](LICENSE)
