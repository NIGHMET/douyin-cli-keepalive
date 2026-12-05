# 安装说明 / Setup

## 安装 / Install

安装 `douyin-open-cli`，并用你的账户登录。从当前仓库目录运行以下命令。

Install `douyin-open-cli` and sign in with your account. Run these commands from the repository directory.

```powershell
douyin-open-cli auth login
./scripts/install.ps1
./scripts/status.ps1
```

Windows 安装器注册名为 `DouyinCliKeepalive` 的任务。默认每四小时运行，并在登录时触发。Linux 和 macOS 安装器需要 PowerShell 7 和可用的 cron，按整点设置，不添加开机任务。定时功能请在实际使用的系统验证。

On Windows, the installer registers `DouyinCliKeepalive`. It runs at sign-in and every four hours by default. The Linux and macOS installer requires PowerShell 7 and an active cron service. Its jobs run at scheduled clock times. Verify scheduling on your target system.

```powershell
./scripts/install.ps1 -IntervalHours 3
./scripts/install.ps1 -Force
```

## 验证 / Verify

检查 `status.ps1` 的调度状态，或运行精简诊断。Windows 上可用下面的命令核对系统记录的上次和下次运行：

Review the schedule in `status.ps1` or run the concise diagnostics. On Windows, you can check the operating system's record of the previous and next run.

```powershell
./tools/diagnose.ps1
Get-ScheduledTaskInfo -TaskName DouyinCliKeepalive | Select-Object LastRunTime, LastTaskResult, NextRunTime
```

如果 CLI 提示需要重新授权，请按官方流程运行 `douyin-open-cli auth login`。任务成功运行只表示本次检查完成。

If the CLI requires reauthorization, run `douyin-open-cli auth login` and follow the official instructions. A successful scheduled run confirms completion of that check.

## 卸载计划任务 / Uninstall the schedule

```powershell
./scripts/install.ps1 -Uninstall
```

卸载完成后，CLI 登录仍由官方 CLI 管理。

After uninstalling the schedule, manage sign-in through the official CLI.
