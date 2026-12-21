import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

void main(List<String> arguments) async {
  await build(arguments, (input, output) async {
    if (!input.config.buildCodeAssets) return;
    final os = input.config.code.targetOS;
    if (os != OS.linux && os != OS.macOS) return;
    await CBuilder.library(
      name: 'shizuku_files',
      assetName: 'audio/posix_file.dart',
      sources: ['native/posix_file.c'],
    ).run(input: input, output: output);
  });
}
