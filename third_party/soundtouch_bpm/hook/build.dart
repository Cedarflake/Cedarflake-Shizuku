import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

void main(List<String> arguments) async {
  await build(arguments, (input, output) async {
    if (!input.config.buildCodeAssets) return;
    if (input.config.code.targetOS != OS.windows) {
      throw UnsupportedError('soundtouch_bpm supports Windows.');
    }

    await CBuilder.library(
      name: 'soundtouch_bpm',
      assetName: 'soundtouch_bpm',
      sources: [
        'src/soundtouch_bpm.cpp',
        'src/vendor/soundtouch/source/SoundTouch/BPMDetect.cpp',
        'src/vendor/soundtouch/source/SoundTouch/FIFOSampleBuffer.cpp',
        'src/vendor/soundtouch/source/SoundTouch/PeakFinder.cpp',
      ],
      includes: [
        'src',
        'src/vendor/soundtouch/include',
        'src/vendor/soundtouch/source/SoundTouch',
      ],
      language: Language.cpp,
      std: 'c++17',
      flags: ['/EHsc', '/MD'],
      defines: {'SOUNDTOUCH_FLOAT_SAMPLES': '1'},
      linkModePreference: LinkModePreference.dynamic,
    ).run(input: input, output: output);
  });
}
