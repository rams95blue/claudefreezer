# Claude Freezer v1.4.2 — Cowork recovery

Unfreeze can now recover a saved Automatic or Manual startup setting when Cowork is disabled and an older session left no registry fallback marker.

## Recovering after an incomplete Unfreeze

1. Close older versions. Keep the existing settings and select **Unfreeze** directly. Turn off **Launch on unlock** if you want Claude Desktop to remain closed.
2. If **Recover Cowork startup?** appears, check the saved mode. Continue only if you want that mode restored. Cancel leaves all settings unchanged. This may reverse a manual change made in Autoruns.
3. Approve elevation. If Windows returns access denied (5), the confirmed recovery can write the saved startup value to `HKLM\SYSTEM\CurrentControlSet\Services\CoworkVMService\Start` after checking the service image and current setting.
4. Review **Activity → Cowork verification**. Automatic should show Auto and Start=2. Manual should show Manual and Start=3. Running state depends on the saved baseline.
5. If the saved value is correct but the live mode is still Disabled, restart Windows and select Unfreeze again. If the registry write fails, keep the rollback data and check the warnings.

Freezer waits for the startup mode to match before requesting a service start. It records successful disable operations through both service configuration and registry fallback. Both guards remain off by default.

## SHA-256

`ClaudeFreezer_v1.4.2.exe`

```text
583564024ec0789301a947c73d0488cd1cfd3da02bc8708ae6c3c0672b36ea63
```

```powershell
Get-FileHash .\ClaudeFreezer_v1.4.2.exe -Algorithm SHA256
```

Windows x64 · Portable · Unsigned · MIT license

The service and recovery tests use mocks. Native Windows permissions, restart behavior and rollback still require testing.
