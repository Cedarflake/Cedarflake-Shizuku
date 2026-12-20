import 'dart:typed_data';

Uint8List silentWav({
  int seconds = 12,
  int sampleRate = 48000,
  int channels = 1,
}) => _pcmSilence(sampleRate, sampleRate * seconds, channels: channels);

/// Ten milliseconds for catalog tests that only need a decodable file.
Uint8List shortWav() => _pcmSilence(8000, 80);

Uint8List _pcmSilence(int sampleRate, int samples, {int channels = 1}) {
  final frameSize = channels * 2;
  final size = samples * frameSize;
  final bytes = Uint8List(44 + size);
  final header = ByteData.sublistView(bytes);
  void text(int offset, String value) =>
      bytes.setRange(offset, offset + value.length, value.codeUnits);
  text(0, 'RIFF');
  header.setUint32(4, size + 36, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, channels, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * frameSize, Endian.little);
  header.setUint16(32, frameSize, Endian.little);
  header.setUint16(34, 16, Endian.little);
  text(36, 'data');
  header.setUint32(40, size, Endian.little);
  return bytes;
}

/// 64 stereo blocks of 2,041 samples at 32 kHz, with a recorder's rounded
/// byte rate. A zero predictor and zero indices encode silence.
Uint8List silentImaWave() {
  const size = 2048 * 64;
  final bytes = Uint8List(48 + size);
  final header = ByteData.sublistView(bytes);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  header.setUint32(4, size + 40, Endian.little);
  bytes.setRange(8, 16, 'WAVEfmt '.codeUnits);
  header.setUint32(16, 20, Endian.little);
  header.setUint16(20, 17, Endian.little);
  header.setUint16(22, 2, Endian.little);
  header.setUint32(24, 32000, Endian.little);
  header.setUint32(28, 32000, Endian.little);
  header.setUint16(32, 2048, Endian.little);
  header.setUint16(34, 4, Endian.little);
  header.setUint16(36, 2, Endian.little);
  header.setUint16(38, 2041, Endian.little);
  bytes.setRange(40, 44, 'data'.codeUnits);
  header.setUint32(44, size, Endian.little);
  return bytes;
}
