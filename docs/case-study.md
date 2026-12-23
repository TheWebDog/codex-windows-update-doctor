# One update, three registration paths

On 23 December 2026, ChatGPT Desktop on Windows 10 x64 (19045) closed after showing update progress. Reopening it brought back the update button. The current user's package remained at `26.1215.8310.0`. The target was `26.1218.5643.0`.

The table uses relative times from the AppXDeploymentServer Operational log. Deployment attempts were grouped by Activity ID. Repeated Stage events are separate operations.

| Elapsed | Observation |
| --- | --- |
| 00:00 | Event 400 confirmed Stage. Event 603 started a package family request with ForceTargetApplicationShutdownOption and RegisterHighestVersion. |
| 00:02 | Event 9650 reported successful sandbox service termination. Event 638 still listed the app. Events 419 and 404 reported 0x800700E9 and 0x80073CF9. |
| 02:35 | Another successful Stage. |
| 07:55 and 08:29 | Manual manifest registration failed with 0x80073D02. The later attempt ran after a check found no ChatGPT.exe. Both attempts logged service termination and an app still running. |
| 11:02 | Another successful Stage of the same target. |
| 12:49 | Manual manifest registration requested target application shutdown. |
| 13:19 | Event 400 confirmed Register. Get-AppxPackage later returned the target version with status Ok. |

The earlier one-off script used `Add-AppxPackage -Register -DisableDevelopmentMode` with a local manifest, adding `-ForceTargetApplicationShutdown` on the successful attempt. This case motivated the utility. The packaged tool was tested against real event history and the installed manifest, with mutations covered by fixtures.

The updater had already requested target shutdown. The later success involved a different registration path, another Stage and different timing. It does not isolate the cause. The exact lock holder remains unknown. A useful next measurement would be the affected app's process state at event 638 and how the updater handles a failed registration before relaunch.

[Related upstream discussion](https://github.com/openai/codex/issues/64577)
