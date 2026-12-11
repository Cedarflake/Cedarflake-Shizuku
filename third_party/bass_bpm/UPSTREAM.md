# BASS BPM upstream dependencies

## Pinned Windows x64 artifacts

| Library | Runtime version | API version value | Official archive |
| --- | --- | --- | --- |
| BASS | 2.4.18.3 | `0x02041203` | [bass24.zip](https://www.un4seen.com/files/bass24.zip) |
| BASS FX | 2.4.12.6 | `0x02040c06` | [bass_fx24.zip](https://www.un4seen.com/files/z/0/bass_fx24.zip) |

Versions were checked using `BASS_GetVersion` and `BASS_FX_GetVersion` on the
exact x64 binaries. The BASS FX archive's text/header still describes 2.4.12.1;
the shipped binary reports 2.4.12.6. Windows file-version strings alone do not
identify these releases precisely.

| Artifact | SHA-256 |
| --- | --- |
| `bass24.zip` | `3a03ec9a33d0f4f9d167660da51c8bb1432e8977496995455ab137277d69636e` |
| `bass24.zip:x64/bass.dll` | `febb2cf1882d554c3a958280777da0b69f07de6e262df271de11c56e4a54afd4` |
| `bass_fx24.zip` | `a4baf602865941963127acb15ed12627d108189f99c2757970432ae7da0366cd` |
| `bass_fx24.zip:x64/bass_fx.dll` | `a6e1847eef52d882b4137af514d834c2e220daceb417c821d1e502fb7a34c84a` |

The official download URLs are not versioned. A replacement archive requires
reviewing versions, licences and bounded analysis behavior before updating the
pinned hashes. The build does not accept an unverified replacement.

## API and packaging evidence

- [BASS distribution and licensing](https://www.un4seen.com/bass.html).
- [BASS_Init](https://www.un4seen.com/doc/bass/BASS_Init.html): device 0 is no sound.
- [BASS_StreamCreateFile](https://www.un4seen.com/doc/bass/BASS_StreamCreateFile.html):
  memory ownership and decode-only float flags.
- BASS FX's official archive supplies `C/bass_fx.h`, `C/bpm/bpm.c` and
  `bass_fx.chm`. The adapter calls `BASS_FX_BPM_DecodeGet` with
  `40 | (320 << 16)`, no background flag and no `BASS_FX_BPM_MULT2`.
  The call owns and explicitly frees its BPM and stream handles.
- [code_assets 2.2.0](https://pub.dev/packages/code_assets/versions/2.2.0) and
  [hooks 2.2.0](https://pub.dev/packages/hooks/versions/2.2.0) supply
  `CodeAsset`, `DynamicLoadingBundled` and the serialized shared hook cache.
- [archive 4.7.1](https://pub.dev/packages/archive/versions/4.7.1) supplies ZIP
  parsing and selected-member decompression; no custom ZIP parser is included.

## Licensing and credits

BASS is copyright (c) 1999–2025 Un4seen Developments Ltd. The original
[licence and credits](licenses/bass.txt) permit qualifying non-commercial use for
free and describe paid commercial licences. Commercial distribution must have
an applicable BASS licence; no such purchase is represented by this integration.

BASS FX is copyright (c) 2002–2018 JOBnik! / Arthur Aminov. Its original
[notice](licenses/bass_fx.txt) permits commercial use with credit and identifies
its included SoundTouch, filter, Freeverb and pitch-shifting components.
Preserve those upstream credits and terms. The downloaded binaries are not
relicensed as application source and are not committed to this repository.
