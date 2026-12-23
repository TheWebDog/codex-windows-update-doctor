# Codex Windows Update Doctor

[![Windows checks](https://github.com/TheWebDog/codex-windows-update-doctor/actions/workflows/test.yml/badge.svg)](https://github.com/TheWebDog/codex-windows-update-doctor/actions/workflows/test.yml) [![Release](https://img.shields.io/github/v/release/TheWebDog/codex-windows-update-doctor?color=08796a)](https://github.com/TheWebDog/codex-windows-update-doctor/releases/latest) [![ZIP downloads](https://img.shields.io/github/downloads/TheWebDog/codex-windows-update-doctor/total?label=asset%20downloads&color=32689b)](https://github.com/TheWebDog/codex-windows-update-doctor/releases) [![Star on GitHub](https://img.shields.io/github/stars/TheWebDog/codex-windows-update-doctor?style=social)](https://github.com/TheWebDog/codex-windows-update-doctor/stargazers) · [简体中文](README.zh-CN.md)

**ChatGPT closes to update, then offers the same update again?** Check whether Windows staged a newer version but failed to register it for your account. This independent tool reads the deployment log and offers an optional local retry.

**[Download Windows ZIP · v0.1.0](https://github.com/TheWebDog/codex-windows-update-doctor/releases/download/v0.1.0/Doctor-v0.1.0.zip)** · [SHA-256](https://github.com/TheWebDog/codex-windows-update-doctor/releases/download/v0.1.0/SHA256SUMS.txt) · [Inspect the script](Doctor.ps1) · [Report a problem](https://github.com/TheWebDog/codex-windows-update-doctor/issues/new?template=bug.md)

![One observed update. Staging succeeded, registration hit a resource conflict, and a later manual retry succeeded.](docs/update-flow.svg)

| What you see | Where to start |
| --- | --- |
| Repeated update prompt with `OpenAI.Codex`, `0x80073D02` or `0x800700E9` in the log | Run the check. Repair requires a newer staged package in the same family. |
| You only want to understand the failure | Run `Doctor.cmd diagnose` in Command Prompt. It won't close the app. |
| First install, failed download, missing `OpenAI.CodexPrimaryRuntime` or another package | Use the official update channel. These cases are outside this tool's scope. |

For Store-signed `OpenAI.Codex` only. Uses Windows PowerShell locally. No installer downloads, app resets or telemetry.

## Run it

1. Download **Doctor-v0.1.0.zip** from [Releases](https://github.com/TheWebDog/codex-windows-update-doctor/releases/tag/v0.1.0) and extract the whole archive. Keep both scripts together.
2. Double-click **Doctor.cmd** as the affected Windows user. Read the diagnostic summary. Press Enter to decline any prompt.
3. If a newer package is available, save your work, finish running tasks and exit ChatGPT. Type **Y** to try normal registration.
4. If Windows still reports an app in use, the tool offers one optional retry. **Typing FORCE can close the target app, interrupt tasks and lose unsaved work.** You can cancel and reboot instead.
5. Look for `Verified registered version`, then reopen the app manually.

Requires 64-bit Windows PowerShell 5.1, AppX cmdlets and access to the deployment log. Tested locally on Windows 10 x64 build 19045. Scripts are unsigned. If Windows blocks execution, check the release checksum, inspect the files and follow your organization's script policy. Do not lower system-wide policy.

## Command line

Run these from the extracted directory in Command Prompt. The first two commands are read-only.

```bat
Doctor.cmd diagnose
Doctor.cmd report > report.md
Doctor.cmd repair
```

The report and diagnosis share the same Markdown output. A successful report contains the OS build, architecture, package versions, visible process count, sandbox service state, event categories and error codes. Review before sharing. Error output can include local paths. Never paste full event XML or a transcript without review.

## Read the evidence

A shortened example from the [original case](docs/case-study.md), newest event first:

```text
26.1218.5643.0 Register [manifest request, target shutdown requested, sandbox service stopped]
26.1218.5643.0 Stage
26.1218.5643.0 Failure 0x80073D02 [manifest request, sandbox service stopped, app still running]
```

| Result | What to do |
| --- | --- |
| No newer Stage event | Check Microsoft Store. History may be missing or the update may already be installed. |
| 0x80073D02 | Windows reported resources in use. Close the app before a normal retry. |
| 0x80073CF9 | A generic failure. Look for a nested code. In this case 0x800700E9 came with an app-in-use message. |
| Missing or mismatched manifest | Stop. Use the official update channel. Leave WindowsApps permissions unchanged. |

## Scope and safeguards

- Looks back 14 days, up to 3,000 AppX events (400, 404, 603, 638, 9650). Displays the 12 latest matching outcomes. Activity IDs join related signals internally. The event fields and flags are best-effort interpretations of the observed Windows build.
- Chooses the highest newer Stage version for the same package family and architecture. A Stage event is historical evidence. The files may have moved or been removed.
- Before registration, checks the local sibling folder under WindowsApps, rejects links at the package folder and manifest, compares publisher, name, architecture and version, and rechecks the installed version. Windows performs registration. There is no arbitrary manifest input.
- Normal registration comes first. Only a fresh 0x80073D02 or 0x800700E9 error offers a separate target-only shutdown prompt. No automatic forced retry, no service kills, no downgrade.
- Process visibility is partial. A running service, or its absence, cannot identify the lock holder. Other package families, missing downloads, broken installations and managed update policies are outside scope.

[Microsoft AppX error reference](https://learn.microsoft.com/windows/win32/appxpkg/troubleshooting) · [Add-AppxPackage options](https://learn.microsoft.com/powershell/module/appx/add-appxpackage)

## Did it work on your machine?

If this saved you a reinstall, **star this repo** using the button at the top of the page. A [short field report](https://github.com/TheWebDog/codex-windows-update-doctor/issues/new?template=field-report.md) with the Windows build, versions and result also helps test the next release. Please leave out raw logs.

## Contributing

Run `powershell.exe -NoProfile -File .\tests\Doctor.Tests.ps1` on Windows. Fixtures stub registration and prompts. No live update is needed. Include a regression test for changes to package selection or retry behavior. Use the issue template for reproducible failures.

MIT licensed. Independent community project. No affiliation with or endorsement by OpenAI or Microsoft.
