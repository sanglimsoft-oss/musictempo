import 'dart:typed_data';

import 'checks.dart';

/// Sample encodings that can be read and written.
enum WavEncoding {
  /// 16-bit signed integer PCM.
  pcm16,

  /// 32-bit IEEE float.
  float32,
}

/// Decoded audio: interleaved samples in the nominal range -1..1.
class WavAudio {
  /// Creates audio from interleaved [samples].
  WavAudio({
    required this.sampleRate,
    required this.channels,
    required this.samples,
  }) {
    if (sampleRate <= 0) throw ArgumentError.value(sampleRate, 'sampleRate');
    frameCount(samples, channels);
  }

  /// Frames per second.
  final int sampleRate;

  /// Number of interleaved channels.
  final int channels;

  /// Interleaved samples.
  final Float32List samples;

  /// Number of frames.
  int get frames => samples.length ~/ channels;
}

/// Parses a 16-bit or float WAV file. Throws [FormatException] otherwise.
WavAudio decodeWav(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  String tag(int at) => String.fromCharCodes(bytes, at, at + 4);
  if (bytes.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw const FormatException('not a WAV file');
  }
  int? format, channels, sampleRate, bits;
  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final id = tag(offset);
    final size = data.getUint32(offset + 4, Endian.little);
    final body = offset + 8;
    if (body + size > bytes.length) {
      throw FormatException('truncated "$id" chunk');
    }
    if (id == 'fmt ') {
      if (size < 16) throw const FormatException('short fmt chunk');
      format = data.getUint16(body, Endian.little);
      channels = data.getUint16(body + 2, Endian.little);
      sampleRate = data.getUint32(body + 4, Endian.little);
      bits = data.getUint16(body + 14, Endian.little);
      // WAVE_FORMAT_EXTENSIBLE keeps the real format in the sub-format GUID.
      if (format == 0xFFFE && size >= 40) {
        format = data.getUint16(body + 24, Endian.little);
      }
    } else if (id == 'data') {
      if (channels == null || sampleRate == null) {
        throw const FormatException('data before fmt');
      }
      if (channels == 0 || sampleRate == 0) {
        throw const FormatException('invalid fmt chunk');
      }
      final isFloat = format == 3 && bits == 32;
      if (!isFloat && !(format == 1 && bits == 16)) {
        throw FormatException('unsupported format $format, $bits bit');
      }
      final width = isFloat ? 4 : 2;
      if (size % (width * channels) != 0) {
        throw const FormatException('data is not a whole number of frames');
      }
      final samples = Float32List(size ~/ width);
      for (var i = 0; i < samples.length; i++) {
        final at = body + i * width;
        samples[i] = isFloat
            ? data.getFloat32(at, Endian.little)
            : data.getInt16(at, Endian.little) / 32768;
      }
      return WavAudio(
        sampleRate: sampleRate,
        channels: channels,
        samples: samples,
      );
    }
    // Chunks are padded to an even length.
    offset = body + size + (size & 1);
  }
  throw const FormatException('no data chunk');
}

/// Writes [audio] as a WAV file. 16-bit output is clipped to full scale.
Uint8List encodeWav(WavAudio audio,
    {WavEncoding encoding = WavEncoding.pcm16}) {
  final isFloat = encoding == WavEncoding.float32;
  final width = isFloat ? 4 : 2;
  final size = audio.samples.length * width;
  final bytes = Uint8List(44 + size);
  final data = ByteData.sublistView(bytes);
  void tag(int at, String text) => bytes.setAll(at, text.codeUnits);
  void u16(int at, int v) => data.setUint16(at, v, Endian.little);
  void u32(int at, int v) => data.setUint32(at, v, Endian.little);

  tag(0, 'RIFF');
  u32(4, 36 + size);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  u32(16, 16);
  u16(20, isFloat ? 3 : 1);
  u16(22, audio.channels);
  u32(24, audio.sampleRate);
  u32(28, audio.sampleRate * audio.channels * width);
  u16(32, audio.channels * width);
  u16(34, width * 8);
  tag(36, 'data');
  u32(40, size);
  for (var i = 0; i < audio.samples.length; i++) {
    final v = audio.samples[i];
    if (isFloat) {
      data.setFloat32(44 + i * 4, v, Endian.little);
    } else {
      final scaled = v.isNaN ? 0 : (v * 32768).clamp(-32768, 32767).round();
      data.setInt16(44 + i * 2, scaled, Endian.little);
    }
  }
  return bytes;
}
