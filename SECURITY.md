# Security policy

## Report a vulnerability privately

Use [GitHub's private reporting form for Shizuku](https://github.com/Cedarflake/Cedarflake-Shizuku/security/advisories/new).
You can also open **Security → Report a vulnerability** in the repository. Please keep
vulnerability details, proof-of-concept files and private library data out of public
issues and pull requests. Use [public issues](https://github.com/Cedarflake/Cedarflake-Shizuku/issues)
for ordinary defects and feature requests.

Include what you know, even if you cannot reproduce the problem safely.

- Name the release or commit, operating system, CPU architecture and package type
  (Windows ZIP, Linux DEB, macOS DMG or a development build).
- Describe what you did, what happened, the impact and what access another person
  would need to trigger it.
- Give the smallest safe example you can. Identify the relevant audio format, tag,
  playlist, file location or desktop integration. Use generated files or disposable
  copies on a system you control.
- Redact names, paths, credentials, tokens and private URLs from logs and screenshots.
  Please ask before sending a suspicious file. A whole music folder, library database
  or crash dump can disclose your listening history and other personal information.

If you cannot access the form, open a public issue asking for a private contact
method without describing the vulnerability. Coordinate disclosure and any public
credit with the maintainers in private.

## Supported versions

Security fixes target `main` and the next official [release](https://github.com/Cedarflake/Cedarflake-Shizuku/releases)
for Windows, Linux and macOS. Older prereleases do not have separate maintenance
branches. Reports about older builds are welcome. Include whether a newer version
is affected if you already know. There is no need to risk your music to find out.

## What to report

- An audio file, embedded picture, tag, lyric or playlist that can trigger code
  execution, access unrelated files or exhaust resources.
- Changes to original recordings during import or playback, tag writes to the
  wrong file, or unexpected access through links, cloud placeholders or file handoff.
- Exposure of local paths, listening history, playlists or other private data
  beyond the intended user or system controls.
- Loss of saved decisions during recovery, unauthorized control of the player or
  tampering with native libraries, build dependencies or release packages.

## Protect your library

Use the official release page and consult the release notes for signing status.
Compare downloads with the published checksums. A matching checksum alone cannot
authenticate the publisher. Run Shizuku with a regular user account.

Keep backups of recordings and library data before testing a problem. Saving tag
edits writes to the original media, and exported playlists can contain local paths.
See [the user agreement](EULA.md) for details on file access and local data.
