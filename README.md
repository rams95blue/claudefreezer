<p align="center">
  <img src="assets/claude-freezer.png" width="104" alt="Frozen blue pixel-art icon">
</p>

<h1 align="center">Claude Freezer</h1>

<p align="center">
  <strong>v1.4.2 · Windows x64 · Portable</strong><br>
  Pause Claude Desktop between sessions and restore access when you need it.
</p>

Claude Freezer closes Claude Desktop and its helpers, stops the Cowork service, and applies local firewall and package restrictions. **Both background guards are off by default.** You can close the utility after a manual freeze.

<p align="center">
  <img src="assets/screenshot.png" width="600" alt="Claude Freezer v1.4 main window with both optional guards switched off">
</p>

*Captured from the previous v1.4 executable under Wine in an isolated VM without Claude installed. This preview shows the interface only. Windows service and firewall behavior still needs testing.*

## Cowork recovery in v1.4.2

See the [release notes](RELEASE.md) for the missing marker recovery prompt, restart handling and verification steps.

## Quick start

1. Download [ClaudeFreezer_v1.4.2.exe](bin/ClaudeFreezer_v1.4.2.exe) or build it from [source](src/). The included binary is unsigned. Its SHA-256 digest is in [SHA256SUMS](SHA256SUMS).
2. Open it normally. Approve the Windows administrator prompt when you choose an action.
3. Save any work in Claude and Cowork. Select **Freeze** and review the change report in **Activity**.
4. Select **Unfreeze** to restore access. Switch off **Launch on unlock** first if you want Claude to stay closed.

> [!WARNING]
> Changes apply to all Windows accounts. Freezing can forcibly close processes and discard unsaved work. The utility targets the `Claude_pzs8sxrjxfjjc` Windows package and `CoworkVMService`. Other installation formats are outside its scope.

**Upgrading from v1.3 or earlier?** Close the previous window and choose **Stop guards** in v1.4.2 to remove old scheduled tasks while keeping your current restrictions. Opening the new version alone leaves existing tasks in place.

## Controls

| Action | What changes |
| --- | --- |
| **Freeze** | Stops Claude and Cowork, requests Windows package disabling, saves and disables matching outbound allowances, and adds inbound and outbound blocks. |
| **Unfreeze** | Removes Freezer tasks and blocks, releases locks and restores the package, service and matching firewall settings Freezer changed. |
| **Scan & Repair** | Checks local and active firewall rules against the saved mode. It verifies replacement blocks before removing obsolete ones and skips ambiguous display names. |
| **Stop guards** | Removes the two Freezer tasks and cancels any timer. An open session stays open until you freeze it manually. |
| **Temporary access** | Requires the update watcher. Opens a 15-, 60- or 240-minute session and refreezes on a later check after exit, timeout or reboot. |
| **Activity** | Shows the latest manual and background reports, including names, counts, affected paths and warnings. Review paths before sharing a report. |

## Optional background guards

The switches select what to apply on your next action. The top panel shows the last applied settings. Closing the window does not remove installed tasks.

| Guard | Scheduled task | Behavior while frozen |
| --- | --- | --- |
| Update watcher | `ClaudeFreezer-Guard-81C2` | Checks for new package builds, services and firewall rules at boot and about every two minutes. |
| File guard | `ClaudeFreezer-Files-81C2` | Keeps a PowerShell process running to hold file locks and rescan matching app folders about every 15 seconds. May delay updates. |

Both tasks run as SYSTEM when enabled. **With both off**, there are no ongoing Freezer checks after the window closes. Reapply Freeze after a Claude update. File locks cannot unload code already in memory, prevent every call, or protect copies outside the package.

## Verification and recovery

The target environment is Windows 10/11 x64 with Windows PowerShell 5.1, Task Scheduler and Windows Firewall. Windows can reject individual changes. Review **Activity** and the [audit notes](AUDIT.md) before relying on the result.

For a read-only check, open Windows PowerShell as administrator in the repository root and run the following if local script policy permits.

```powershell
.\VerifyFreeze.ps1
```

If the GUI is unavailable, run **one** of the following commands from the repository root in an elevated terminal.

```powershell
# Stop both guards and keep current restrictions
.\bin\ClaudeFreezer_v1.4.2.exe /apply 6 0 1 0

# Alternatively, restore access without launching Claude
.\bin\ClaudeFreezer_v1.4.2.exe /apply 3 0 1 0
```

Keep `HKLM\SOFTWARE\ClaudeFreezer81C2` until cleanup succeeds. It stores rollback data and activity history. Unfreeze before removing the utility if you want to undo its changes.

## Build from source

The Win32 interface is written in C++. The executable embeds its PowerShell scripts and icon at build time. Run these commands from the repository root on Windows with Python on your PATH.

```powershell
python -m pip install ziglang==0.13.0
.\src\build.cmd
```

The build writes `src\ClaudeFreezer_v1.4.2.exe`. The prebuilt release in `bin\` stays unchanged.

[Guard option tests](tests/guard_options.cpp) exercise the C++ routing logic. The [PowerShell routing test](tests/guard_routing.ps1) uses mock tasks. Neither exercises the real Windows firewall or Task Scheduler.

## License

Claude Freezer is released under the [MIT License](LICENSE).

---

Independent utility. Claude Freezer is not affiliated with or endorsed by Anthropic.
