# Cedarflake Shizuku End User License Agreement

Last updated 21 December 2026

Cedarflake Shizuku is a local music player for Windows, Linux and macOS. This
agreement explains which terms apply to the player, the software shipped with it
and the music you choose to play.

## 1. Shizuku code and documentation

Copyright 2026 Cedarflake Shizuku contributors.

Except where separate terms apply, the contributors license Shizuku's original code
and documentation under the [Apache License, Version 2.0](LICENSE). This includes
the compiled form of that code. You may use, copy, modify and distribute those
works, including commercially, subject to the Apache License. See the
[source repository](https://github.com/Cedarflake/Cedarflake-Shizuku) for the code.

This agreement adds no conditions to the rights granted under the Apache License.
If there is a conflict, the applicable license governs each component. The
complete download includes components and branding with separate terms.

## 2. Third-party software

Open **Settings → About → Open source licenses** to read component notices.
The desktop packages also include license files alongside this agreement.

- **BASS** by Un4seen Developments Ltd. is proprietary. Shizuku uses it for tempo
  analysis. The free terms cover non-commercial entities whose products generate
  no revenue, including from sales or advertising. Anyone shipping a commercial
  product with BASS must obtain the applicable [BASS license](https://www.un4seen.com/bass.html).
  Shizuku grants no commercial license to BASS.
- **BASS FX** by JOBnik! (Arthur Aminov) has its own terms and attribution
  requirements. Keep the author's credit and observe the conditions for distributing
  the BASS FX package. See the [BASS and BASS FX notices](https://github.com/Cedarflake/Cedarflake-Shizuku/tree/main/third_party/bass_bpm/licenses).
- **libmpv** is used for audio playback under the GNU Lesser General Public
  License, version 3 or later. Its dependencies, including FFmpeg, retain their
  own licenses. The [release page](https://github.com/Cedarflake/Cedarflake-Shizuku/releases)
  provides the matching libmpv source archive and build scripts. You may replace
  libmpv with a compatible modified version and reverse engineer the combined
  work to debug those changes under the [LGPL](https://spdx.org/licenses/LGPL-3.0-or-later.html).
- Flutter, the other libraries, fonts and adapted playback symbols retain
  their respective licenses and notices.

## 3. Branding and redistribution

The Shizuku logo, application icons and wordmark are separate artwork. Their
rights holders reserve the rights to those designs. The Apache License for the
code and documentation does not cover that artwork. This includes the branding
in `assets/branding/`, the wordmark in `docs/images/shizuku.png`, the Windows icon in
`windows/runner/resources/app_icon.ico` and the macOS icons in
`macos/Runner/Assets.xcassets/AppIcon.appiconset/`.

You can display the branding as part of using the official player. For your own
distribution, use your own artwork unless you have permission or applicable law
permits the use. Keep required attribution notices and identify modified files.
Section 6 of the Apache License governs use of names and marks for attribution.
Do not imply endorsement by the contributors.

### Third-party display

The [Cedarflake brand and media guidelines v1.1](https://github.com/Cedarflake/Cedarflake/blob/2570cf86bc26c2162460a3a6864219aea6edb276/BRANDING.md#third-party-display)
cover the Shizuku artwork listed above, the files on the
[Shizuku media list](https://github.com/Cedarflake/Cedarflake-Shizuku/tree/main/docs/images)
and your own captures of the interface. The display terms follow.

You may copy, host and display the listed brand marks and approved media to
identify, describe or discuss the project. No fee or prior approval is required.
This includes software directories, rankings, reviews, comparisons, tutorials,
news, research and factual examples of applications that use a library.
Positive, neutral and critical coverage are equally welcome on commercial, subscriber-funded and
ad-supported channels. Make clear which project is shown. A link to the official
project is welcome but optional.

**Brand marks.** You may resize marks proportionally, compress them or convert
their format while preserving their appearance. This permission does not cover
redesigning a mark or using it to brand another product, fork or modified build.

**Screenshots and demonstrations.** You may use the exact official media
listed by the project, subject to each entry's conditions. You may also share
your own screenshots and recordings of the interface for the purposes above.
For all media, this permission covers only the parts Cedarflake can license.
It grants no rights in someone else's recording, private data, photos, cover
art, lyrics, music or other third-party content. Check those rights separately
and redact sensitive information.

You may resize, compress, convert, crop or excerpt media and add captions,
annotations, commentary or privacy masking. Keep the result faithful to the
product. Disclose edits that could change how viewers understand its features,
speed or behavior. Do not present a mockup as a real screen.

**Promotion and reuse.** A library author may show that a project uses the
library. Using the project to advertise another product or service requires
separate permission. Do not misattribute features, impersonate the project,
fabricate official statements or falsely imply affiliation, sponsorship or
endorsement.

This permission does not cover selling the media as design assets, extracting
elements for independent reuse or repurposing a demo as another product's
interface, decoration or animation. Software reuse follows its own license.
Nothing here limits rights you have under applicable law or other licenses,
including Apache-2.0 where it applies.

## 4. Your music and local data

You and other rights holders keep your rights in the recordings, lyrics, artwork
and playlists you use with Shizuku. You are responsible for having permission to
use or share that material. The contributors acquire no rights to it through the
player.

Shizuku reads selected files and folders to build a local library. It stores
information such as paths, tags, artwork, favorites, playlists, listening history,
queue position and preferences on your device. Tempo analysis runs locally.
System media controls may display the current title, artist and artwork.
Exported playlists can reveal file paths. Review them before sharing.

## 5. File changes and backups

Importing, scanning and playing music leave the original recordings in place.
Removing a folder from the library or deleting a playlist leaves its audio files
on disk. Saving changes to tags, embedded lyrics or artwork writes to the
original files. Review the selected tracks and back up important recordings
before editing them, especially in a batch.

Keep a separate backup of your library data. A playlist export contains references
to tracks and cannot restore missing audio files.

## 6. Releases and warranty

Check the [release notes](https://github.com/Cedarflake/Cedarflake-Shizuku/releases)
for platform requirements, installation instructions and known limitations.
Prereleases may contain unfinished features or defects. Future updates and
continued support are not guaranteed.

Sections 7 and 8 of the [Apache License](LICENSE) describe the warranty disclaimer
and liability limits for the works it covers. Unless required by law or agreed
in writing, those works are provided as is. Nothing here limits rights or
excludes liability where applicable law does not allow it.

## 7. Changes and contact

The repository publishes revisions of this agreement with an updated date.
A revision does not withdraw permissions already granted under an applicable
license. You may stop using Shizuku at any time.

Use the [issue tracker](https://github.com/Cedarflake/Cedarflake-Shizuku/issues)
for general questions. To report a vulnerability, follow the [security policy](SECURITY.md).
