# Codex Windows Update Doctor

[![Windows checks](https://github.com/TheWebDog/codex-windows-update-doctor/actions/workflows/test.yml/badge.svg)](https://github.com/TheWebDog/codex-windows-update-doctor/actions/workflows/test.yml) [![Release](https://img.shields.io/github/v/release/TheWebDog/codex-windows-update-doctor?color=08796a)](https://github.com/TheWebDog/codex-windows-update-doctor/releases/latest) [![ZIP downloads](https://img.shields.io/github/downloads/TheWebDog/codex-windows-update-doctor/total?label=asset%20downloads&color=32689b)](https://github.com/TheWebDog/codex-windows-update-doctor/releases) [![Star on GitHub](https://img.shields.io/github/stars/TheWebDog/codex-windows-update-doctor?style=social)](https://github.com/TheWebDog/codex-windows-update-doctor/stargazers) · [English](README.md)

**ChatGPT 更新完就退出，重开又提示更新？** 先查 Windows 有没有把新版下载到本机，却没能给你的账户注册。这个独立工具能读懂部署日志，并在你确认后重试注册。

**[下载 Windows 版 ZIP · v0.1.0](https://github.com/TheWebDog/codex-windows-update-doctor/releases/download/v0.1.0/Doctor-v0.1.0.zip)**　[校验文件](https://github.com/TheWebDog/codex-windows-update-doctor/releases/download/v0.1.0/SHA256SUMS.txt)　[查看源码](Doctor.ps1)　[反馈问题](https://github.com/TheWebDog/codex-windows-update-doctor/issues/new?template=bug.md)

![实际案例示意图。暂存成功，注册时资源被占用，稍后重试注册成功。](docs/update-flow-zh.svg)

| 你看到的情况 | 下一步 |
| --- | --- |
| 更新按钮反复出现，日志提到 `OpenAI.Codex`、`0x80073D02` 或 `0x800700E9` | 先运行诊断。查到同一包族的更高版本后才有修复选项。 |
| 只是想弄清失败原因 | 在 CMD 运行 `Doctor.cmd diagnose`，只读，不关闭应用。 |
| 首次安装、下载失败、缺少 `OpenAI.CodexPrimaryRuntime` 或其他包 | 本工具不适用，请使用官方更新渠道。 |

仅支持微软商店签名的 `OpenAI.Codex`。在本机运行，无需另装依赖。不会自行下载软件、重置应用数据或上传日志。

## 怎么用

1. 下载发布页中的 **Doctor-v0.1.0.zip**，完整解压。把两个脚本放在同一个目录。
2. 用遇到问题的 Windows 账户双击 **Doctor.cmd**。先看诊断结果，遇到提示直接回车就能取消。
3. 如果找到了更高版本，请先保存内容、结束任务并退出 ChatGPT。输入 **Y** 尝试普通注册。
4. 仅当本次注册仍报告占用时，才会出现第二次提示。**输入大写 FORCE 可能关闭客户端、中断任务并丢失未保存内容。** 也可以取消，重启电脑后再试。
5. 看到 `Verified registered version` 后，手动打开应用确认。

需要 64 位 Windows PowerShell 5.1、AppX 命令和部署日志读取权限。实机验证环境为 Windows 10 x64，内部版本 19045。脚本未经数字签名。如果系统拦截，请核对发布包校验值、检查源码并遵守本机脚本管理策略。不要降低全局执行策略。

## 在命令提示符中使用

在解压目录打开 CMD，前两条命令只读取系统信息。第二条会把相同的摘要写入 Markdown 文件。

```bat
Doctor.cmd diagnose
Doctor.cmd report > report.md
Doctor.cmd repair
```

摘要包括系统版本、包版本、架构、可见进程数量、沙箱服务状态、事件类型和错误码。分享前仍请检查内容。异常信息可能包含本机路径，请勿直接公开完整日志或终端录屏。

## 看懂结果

| 输出 | 含义及处理方式 |
| --- | --- |
| No newer Stage event | 未查到更高版本的暂存记录，可能已经更新，也可能日志不全。可从微软商店检查更新。 |
| Stage | Windows 成功暂存过安装包，文件是否还在需要另行检查。 |
| Register | 注册成功。记录按时间倒序展示，旧失败记录不会自动消失。 |
| 0x80073D02 | 资源被占用，先正常退出应用。 |
| 0x80073CF9 | 通用安装失败，需要结合内层错误判断。本案例中 0x800700E9 对应应用仍在运行。 |
| 清单缺失或不匹配 | 停止操作，改用官方更新渠道。不要修改 WindowsApps 目录权限。 |

## 检查范围

- 从最近 14 天最多 3,000 条相关 AppX 事件中展示最近 12 条匹配结果。通过活动 ID 关联同一次部署的记录，报告中不输出 ID。不同 Windows 版本的日志字段可能有差异。
- 仅选择同包族、同架构的最高新版。注册前检查 WindowsApps 同级目录、清单、发布者和版本，拒绝包目录及清单上的重解析点，不接受自定义安装路径。
- 只有普通注册本次返回 0x80073D02 或 0x800700E9，才允许单独确认一次针对目标应用的强制重试。不会自动强制退出，也不会降级。
- 进程与服务只是检查时的快照，不能据此断定哪个进程占用了文件。其他包族、安装包尚未下载、安装损坏及组织策略问题不在修复范围内。

## 用上了？说说结果

如果它帮你省下了一次重装，欢迎点一下页面顶部的 **Star ⭐**。也欢迎[告诉我实际效果](https://github.com/TheWebDog/codex-windows-update-doctor/issues/new?template=field-report.md)，写上 Windows 版本、更新前后的包版本和结果即可。请勿附上原始日志。

## 参与开发

在 Windows 下运行 `powershell.exe -NoProfile -File .\tests\Doctor.Tests.ps1`。测试会模拟注册和交互，不触发真实更新。欢迎提交带复现步骤的 Issue 和回归测试。

本项目为独立社区工具，采用 MIT 许可证，与 OpenAI 和微软无官方关联。
