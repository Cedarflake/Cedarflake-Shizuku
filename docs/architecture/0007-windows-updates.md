# ADR 0007: Windows update ownership

Status: accepted for the R9 Windows candidates

## Identity and routing

[Packaging](../../tool/windows/release_package.ps1) stages the same allowlisted x64 application
for each channel. `data/shizuku-build.json` identifies the distribution, repository,
source revision, Quality run and attempt, version, build number and SHA-256 of the
common file inventory before distribution-specific additions. Keep the build number
strictly increasing across releases. Windows Installer compares `major.minor.build`
and MSIX uses `major.minor.build.0`. A release also has to increase the visible
semantic version.

| Distribution | Evidence at startup | Replacement owner |
| --- | --- | --- |
| Installed | The executable directory matches the 64-bit machine registration | Windows Installer, with a stable upgrade family and a new product code per numeric version |
| Portable | The executable lives in the launcher's `current` directory with the portable marker and version metadata | Velopack full update, using a verified copy of its directory rollback build |
| MSIX | The process has a package identity | Windows package deployment |
| Other | Missing or inconsistent evidence, including development builds | No direct update |

An unsigned MSIX has a [test publisher identity](https://learn.microsoft.com/windows/msix/package/unsigned-package).
The release includes this optional test package and its own provenance manifest.
The in-app update index only offers MSI and portable downloads. A future signed
or Store package needs its own identity and a migration decision.

## Discovery, download and restart

`AppUpdates` schedules one check after startup or when the previous day's check
expires. Turning off automatic checks cancels background discovery. Manual checks
remain available. A stable build excludes prereleases. The application sends no
catalog data or local paths. GitHub receives normal HTTPS requests for the public
release list and selected release assets.

The GitHub adapter accepts only fixed release endpoints and GitHub asset hosts.
It checks the release target revision, publication digests, asset names, length
limits and the update index before offering a download. Both the index and its
digest come from GitHub. This detects mismatches and corruption and relies on
control of the official repository. It does not provide independent publisher
authentication. No command, executable path or download host comes from the index.

Only the listener starts a download. A private staging directory holds a partial
file until length and SHA-256 match. Regular exit cancels the request and discards
the staged file. Restart is a second action. A detached helper validates the
running process, distribution and package again, retains read handles and signals
readiness. The application closes its audio and library owners before committing.
Concurrent close requests share one pending commit. A failed commit can be
retried. Once the helper accepts the marker, retrying native window close
reuses that result without submitting the marker again.
The helper waits for that process to exit and requires the commit marker. It invokes
the corresponding replacement engine and reopens the player. The next startup
compares the running build with the saved receipt. Failures leave the session
in the user's application data directory, outside the binaries.

The portable package uses the MIT-licensed Velopack 1.2.161 engine with
[Ame's directory rollback correction](https://github.com/Cedarflake/Cedarflake-Ame/blob/v0.1.0-beta.8/tool/patches/velopack-1.2.161-directory-rollback.patch).
[Portable packaging](../../tool/windows/release_portable.ps1) pins the tooling, source
archive and extracted engine and ships its notice. Requalify replacement and
recovery before changing that binary.
