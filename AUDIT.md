# Claude Freezer 1.4.2 testing

PowerShell simulations covered missing markers, explicit recovery, refused writes, an already running service, stale live startup state, repeat after a simulated reboot, Manual recovery and unexpected registry values. The 32 mock routing cases and 144 C++ guard cases passed again. Native Windows behavior remains unverified.

# Claude Freezer 1.4.1 testing

PowerShell 7 on Linux parsed the scripts and passed the 32 guard-routing cases and simulated Cowork tests. These cover access denial, rejected writes, unexpected service paths, repeated Freeze, manual rollback and watcher behavior. The C++ test passed all 144 guard combinations.

On a Windows test system, compare the output of VerifyFreeze.ps1 before and after Freeze, after a reboot and after Unfreeze. For an initial baseline without Freezer settings, record the service state and startup mode in Services first. Check delayed automatic start separately. The service manager and registry were simulated during development.

## Prior release audit

# Claude Freezer 1.4 code audit

Scope covers the v1.3 Win32 controller, elevated worker, Windows PowerShell
engine and scheduled task lifecycle. This is a source review and build
check. It does not certify Windows runtime behavior.

| Finding in v1.3 | Change in v1.4 |
|---|---|
| The update watcher defaulted to on and Freeze always started the file task. | Two independent choices start off. Manual Freeze removes existing Freezer tasks and applies the one-time controls. |
| Temporary access enabled monitoring implicitly. | The UI and worker reject timed access without explicit watcher selection. File guarding remains optional. |
| No separate control removed tasks while preserving a freeze. | Stop guards disarms future runs, releases file locks, removes identified tasks and checks removal. |
| A file guard warning would appear even when locks were intentionally off. | Health checks follow the applied selection. Legacy lock status and partial task cleanup are flagged. |
| The worker could consume an incomplete embedded payload or show an older report. | Resource length, pipe writes, request parameters and a per-action report identifier are checked before automatic launch. |
| Hidden GUI repeatedly checked packages and services. | Inventory polling pauses when hidden or minimized. |
| An empty final package inventory could be treated as success. | Freeze reports missing packages or a build disappearing during verification. |

## Checks performed

- Compiled and ran tests/guard_options.cpp on the build host. It uses the
  same C++ options header as the program and checks 144 routing combinations
  plus invalid arguments. It does not run Task Scheduler.
- Parsed the PowerShell sources and diagnostic with a syntax parser.
  tests/guard_routing.ps1 is an additional mock test for Windows PowerShell.
  It was parsed only, not executed here.
- Tested firewall matching offline with a sample export, including duplicate
  names, unrelated paths, newer versions and helpers.
- Checked the x64 GUI binary, non-elevated manifest, seven icon resources,
  embedded script bytes, archive contents and executable checksum.

## Windows checks still needed

On a test machine, verify Stop guards with legacy tasks present. Confirm
no tasks remain after manual Freeze. Test each guard independently, a
timed session and a reboot. Check both rollback paths and confirm firewall
and service settings against the original state. An earlier task can
remain until a user approves cleanup. Managed policy can deny changes.

## Limits

The status line records applied choices and last checks. It is not a live
Task Scheduler inventory. Use VerifyFreeze.ps1 to inspect current tasks.
The update watcher is periodic. File locks are advisory evidence of read
denial and cannot certify all execution is prevented. Windows execution,
UAC, file locking and policy restoration were not tested on this host.
