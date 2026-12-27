![Cedarflake Shizuku](docs/images/shizuku.png)

<p align="center">English | <a href="./README.zh-Hans.md">简体中文</a> | <a href="./README.ja.md">日本語</a></p>

Shizuku is a local music player for Windows, Linux and macOS. Its progress bar
moves with the music. Watch the wave stretch out during a quiet passage,
then tighten and pick up speed as the drums come in.

![Shizuku’s progress bar moving as the drums come in](docs/images/shizuku-wave.gif)

*Ophidian — The Stars. This silent loop holds the playhead still so you can see how the wave responds to the drums.*

![Shizuku showing Home, synced lyrics, Albums, Favorites with the queue open, cassette-style playlists and audio settings](docs/images/shizuku-showcase.webp)

## Download

**[Download Shizuku from GitHub Releases](https://github.com/Cedarflake/Cedarflake-Shizuku/releases)**

Choose the package for your computer under **Assets**.

| Platform | Package | Getting started |
| --- | --- | --- |
| Windows x64 | MSI or portable ZIP | Run the MSI if offered. For ZIP, extract the whole folder and launch `Cedarflake Shizuku.exe` (`cedarflake_shizuku.exe` in older packages). |
| Windows 11 x64 | Unsigned MSIX (testing) | Follow the PowerShell instructions in the release notes. Administrator access is required. |
| Ubuntu x64 | DEB | Open the package with your software installer, then launch Shizuku. |
| Mac with Apple silicon | DMG | Open the disk image and drag Shizuku to Applications. |

Each release lists its system requirements, installation notes and known issues.

## Start listening

Select **Import folder** on the left and choose your music folder. Your files
stay where they are. Browse **Library** by song, album, artist, genre or
folder, or search by name. Shizuku supports MP3, FLAC, WAV, AAC, M4A, Opus and Ogg.

In **Albums**, drag the record sleeve to flip through your collection without
changing the queue. Click a cover to see the tracks on that album.

Shizuku follows your system language by default. To switch languages, open
**Settings → Appearance and lyrics → App language** and choose **English**,
**简体中文** or **日本語**. Choose **Follow system** to switch back. Song details
and lyrics stay in their original language.

### Follow the music

Click the song title in the playback bar to open **Now playing**. The page
picks up colors from the album cover. Click a line of synced lyrics to hear
it again. Use **Lyrics style** to change the text size and spacing, or
**Lyrics offset** to adjust the timing. Switch to **Mini player** to
keep the wave in view while you work.

If the wave moves ahead of the sound in your Bluetooth headphones, open
**Settings → Output and sync → Wave sync**. Select **Tap to calibrate** and
press the space bar on each beat. Fine-tune the delay, then select **Save**.
Shizuku remembers the setting for that device.

### Pick up where you left off

Shizuku restores your queue and position when you reopen it. Press play to
continue. Choose **Play next** from a song’s menu or drag songs to reorder
them. To save the whole queue, open **Queue** and choose
**Add to playlist → New playlist** at the top.

Save songs and albums to **Favorites**. You can also import and export
M3U and M3U8 playlists.

### Adjust the sound

Playback is gapless by default. Open **Settings → Playback and effects** to
turn on **Crossfade** or adjust the ten-band **Equalizer**. Use the speed
button on the playback bar to choose a speed from 0.5× to 2×. By default,
Shizuku keeps the original pitch.

To switch speakers or headphones, go to **Settings → Output and sync → Output device**.

[How the wave follows the music (in Chinese)](docs/blog/shizuku-wave/README.md)

<sub>The screenshots use a sample library with simulated playback, a moonlit
cover made for this preview and [Open Access paintings from The Met](https://www.metmuseum.org/policies/frequently-asked-questions-image-and-data-resources).
The downloads contain no sample music. For credits, see Open source licenses
in Settings.</sub>

## License and security

Copyright 2026 Cedarflake Shizuku contributors.

Shizuku’s original code and documentation are available under the
[Apache License 2.0](LICENSE).

The logo, app icons and wordmark belong to their respective rights holders.
You may use them, the [listed screenshots and wave demo](docs/images/README.md)
and your own captures in reviews, tutorials and project showcases, including
critical coverage. See the [display terms](EULA.md#third-party-display).
Advertising another product requires separate permission.

Third-party components keep their own terms. The downloads include BASS for
tempo analysis. Commercial products that include BASS require a separate
[BASS license](https://www.un4seen.com/bass.html).

See the [End User License Agreement](EULA.md) for details. Report vulnerabilities
privately using the [security policy](SECURITY.md).
