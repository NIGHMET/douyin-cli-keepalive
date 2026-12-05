# 贡献指南 / Contributing

提交问题时，请附上 `./tools/diagnose.ps1` 的输出、预期结果、系统和 CLI 版本。附上日志或截图前，请移除令牌、会话标识、用户名和本地路径。

When filing an issue, include the output of `./tools/diagnose.ps1`, the expected behavior, your platform, and the CLI version. Remove tokens, session identifiers, usernames, and local paths from any attached logs or screenshots.

## 脚本检查 / Script checks

PowerShell 脚本使用带 BOM 的 UTF-8。请分别在 PowerShell 7 和 Windows PowerShell 5.1 中运行以下检查。PowerShell 7 专用语法如 `??` 不适用于 Windows PowerShell 5.1。

Save PowerShell scripts as UTF-8 with a BOM. Run this check in both PowerShell 7 and Windows PowerShell 5.1. PowerShell 7-only operators such as `??` are incompatible with Windows PowerShell 5.1.

```powershell
./tools/validate.ps1
```

GitHub Actions 会在推送到 `main` 和提交 PR 时分别检查 Windows PowerShell 5.1、Windows 上的 PowerShell 7 和 Ubuntu 上的 PowerShell 7。

GitHub Actions runs the same check on pushes to `main` and pull requests using Windows PowerShell 5.1 and PowerShell 7 on Windows and Ubuntu.

验证解析通过后，可用模拟 CLI 测试登录正常、需要重新授权和 CLI 调用失败这三种结果。在真实机器上验证调度时，请使用你有权操作的账户。

After parsing, test the signed-in, reauthorization, and command-failure paths with a mock CLI. Use an account you are authorized to operate when validating the scheduler on a real machine.
