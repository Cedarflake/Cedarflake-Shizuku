# Release notes

Write the GitHub release body in Simplified Chinese in a UTF-8 Markdown file
named after its tag, such as `v0.1.0-alpha.1.md`. GitHub already shows the
release title. Give a first release or a major milestone a short introduction
that explains who it is for and what they can try.

## Changes

Describe what listeners can do or what changed for them since the previous
published release. Group related commits into one item. Use only headings
that have changes to report.

| Commit type | Heading |
| --- | --- |
| `feat` | 新增 |
| `fix` | 修复 |
| `refactor` | 调整 |
| `perf` | 优化 or 调整 |
| `revert` | 调整 or 移除 |
| `docs` | 文档 |
| `security` | 安全更新 |
| `chore` | 工程维护 |

Skip routine style, test and maintenance work. Leave investigation details,
CI results and acceptance records out of the release body. For a confirmed
issue, describe when it occurs and any available workaround. Put essential
data, compatibility or upgrade warnings before the download section using
a GitHub `IMPORTANT` or `WARNING` alert.

## Downloads and upgrades

After the changes, use **下载与运行** for the first release and **下载与升级**
for later releases. Give each package one line with a direct link, operating
system, CPU and the action to take. Keep upgrade and signing notes short.
Put optional MSIX commands in a collapsed `<details>` section. Link to
[the download guide](downloads.md) for checksums, update files and source
archives. Use an absolute GitHub link in the release body so it also works
on the [Releases page](https://github.com/Cedarflake/Cedarflake-Shizuku/releases).

From the second release onward, end with a link to the full comparison
between the previous published tag and the new tag. Use the form
`https://github.com/Cedarflake/Cedarflake-Shizuku/compare/<previous>...<current>`.

Commit the notes on `main` and add the version to the list below. Use the
[same workflow](../development/verification.md#alpha-and-beta-releases) to publish a
new version or correct the current release's notes.

## Versions

- [v0.1.0-beta.1](v0.1.0-beta.1.md)
- [v0.1.0-alpha.4](v0.1.0-alpha.4.md)
- [v0.1.0-alpha.3](v0.1.0-alpha.3.md)
- [v0.1.0-alpha.2](v0.1.0-alpha.2.md)
- [v0.1.0-alpha.1](v0.1.0-alpha.1.md)
