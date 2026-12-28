# R9 qualification evidence

The [roadmap](../roadmap.md#execution-state) owns stage status. The
[R9 plan](../plans/r9-reliability-and-release.md) describes the checks.
Each result below applies to the stated build and environment.

## Catalog and playback

- **Catalog migration.** An isolated SQLite catalog with 50,000 generated
  tracks migrated from schema 5 to 6. Track IDs and tokens remained distinct.
  Browsing and search passed twice. Saving 100,000 queue entries, updating
  only the cursor and reopening preserved the order, cursor and history.
  Integrity and foreign-key checks passed. These rows were inserted directly,
  so the run did not measure filesystem scan latency.
- **Playback under load.** The [Windows Release runs](playback-stability.md#extended-run)
  combined direct and mixed playback with library activity and paused restoration.
  [Interruption tests](playback-stability.md#interrupted-playback-and-recovery)
  cover changes in output, delayed commands and failed writes. Device events
  were injected. The decoder ran with timed null output.
- **Windows controls.** The [desktop checks](playback-stability.md#native-windows-checks)
  exercised the native accessibility tree, tray, taskbar actions and paused
  media session. A separate Bluetooth check identified the connected headset
  and excluded four speaker or virtual outputs from the calibration prompt.
  Physical buttons, routing during a real disconnect and spoken feedback
  require the corresponding hardware or assistive technology.

## Windows upgrades

The [Windows upgrade checks](../development/verification.md#windows-upgrade-checks)
used isolated Windows Sandbox guests during Alpha 2 qualification. Only the
portable baseline came from an original Alpha 1 release. The MSI and unsigned
MSIX upgrade baselines were test fixtures.

| Route | Observed result |
| --- | --- |
| Portable ZIP | Manual migration preserved a two-song queue, the second song paused at 17 seconds, a favorite and a playlist. The in-app update restarted with the expected build hash. A corrupt download was rejected before exit. A failed replacement reopened the prior build with its session. |
| MSI | Install, upgrade, launch, downgrade refusal and removal passed. The catalog digest matched before and after upgrade. |
| Unsigned MSIX | Install, upgrade, launch, downgrade refusal and removal passed with the x64 Visual C++ runtime installed in the guest. Adding the runtime to the test process's search path alone did not allow packaged launch. |

These runs covered package replacement and recovery. They did not verify
the name and icon shown by Windows during playback and after paused restore
on both Windows 10 and 11. The unsigned test package has its own identity.

## Desktop builds

[Alpha 4](../releases/v0.1.0-alpha.4.md) shipped packages for all three desktop
targets. The [post-Alpha 4 Quality run](https://github.com/Cedarflake/Cedarflake-Shizuku/actions/runs/52347611160)
passed the Windows, Ubuntu x64 and Apple silicon macOS jobs. Windows built its
installer and portable packages and checked the unsigned test package separately.
Linux and macOS ran native audio and catalog tests, exercised playback and
restoration with timed null output, launched with a fresh catalog and checked
the DEB and DMG respectively. The [desktop checks](../development/verification.md#linux-and-macos)
distinguish these results from installed use on the target machines.
