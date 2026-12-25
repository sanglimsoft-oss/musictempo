/// Chunked WAV reading, writing and rendering, so that long tracks never have
/// to be held in memory. Everything here is synchronous: run it in an isolate.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:musictempo_core/musictempo_core.dart';

const _chunk = 1024 * 64;

/// A 16-bit PCM WAV file opened for reading.
class WavReader {
  WavReader._(
    this._file,
    this.sampleRate,
    this.channels,
    this._dataOffset,
    this.frames,
  );

  factory WavReader.open(String path) {
    final file = File(path).openSync();
    try {
      final length = file.lengthSync();
      Uint8List at(int position, int count) {
        file.setPositionSync(position);
        final bytes = file.readSync(count);
        if (bytes.length < count) throw const FormatException('truncated WAV');
        return bytes;
      }

      var offset = 12;
      int? rate, channels;
      while (offset + 8 <= length) {
        final head = at(offset, 8);
        final id = String.fromCharCodes(head, 0, 4);
        final size = ByteData.sublistView(head).getUint32(4, Endian.little);
        if (id == 'fmt ') {
          final fmt = ByteData.sublistView(at(offset + 8, 16));
          channels = fmt.getUint16(2, Endian.little);
          rate = fmt.getUint32(4, Endian.little);
          if (fmt.getUint16(14, Endian.little) != 16) {
            throw const FormatException('expected 16-bit PCM');
          }
        } else if (id == 'data') {
          if (rate == null || channels == null || rate == 0 || channels == 0) {
            throw const FormatException('invalid WAV header');
          }
          final bytes = math.min(size, length - offset - 8);
          return WavReader._(
            file,
            rate,
            channels,
            offset + 8,
            bytes ~/ (2 * channels),
          );
        }
        offset += 8 + size + (size & 1);
      }
      throw const FormatException('no audio data');
    } catch (_) {
      file.closeSync();
      rethrow;
    }
  }

  final RandomAccessFile _file;
  final int sampleRate;
  final int channels;
  final int _dataOffset;
  final int frames;

  /// Up to [count] frames starting at frame [start].
  Float32List read(int start, int count) {
    final n = math.max(0, math.min(count, frames - start));
    _file.setPositionSync(_dataOffset + start * channels * 2);
    final bytes = _file.readSync(n * channels * 2);
    final pcm = Int16List.view(
      bytes.buffer,
      bytes.offsetInBytes,
      bytes.length ~/ 2,
    );
    final out = Float32List(pcm.length);
    for (var i = 0; i < pcm.length; i++) {
      out[i] = pcm[i] / 32768;
    }
    return out;
  }

  void close() => _file.closeSync();
}

/// Writes a 16-bit WAV file piece by piece.
class WavWriter {
  WavWriter(String path, {required int sampleRate, required this.channels})
    : _file = File(path).openSync(mode: FileMode.write) {
    _file.writeFromSync(
      encodeWav(
        WavAudio(
          sampleRate: sampleRate,
          channels: channels,
          samples: Float32List(0),
        ),
      ),
    );
  }

  final RandomAccessFile _file;
  final int channels;
  int _bytes = 0;

  int get frames => _bytes ~/ (2 * channels);

  void add(Float32List samples) {
    final pcm = Int16List(samples.length);
    for (var i = 0; i < samples.length; i++) {
      pcm[i] = (samples[i] * 32768).clamp(-32768, 32767).round();
    }
    _file.writeFromSync(Uint8List.view(pcm.buffer));
    _bytes += pcm.lengthInBytes;
  }

  void close() {
    final size = ByteData(4)..setUint32(0, 36 + _bytes, Endian.little);
    _file.setPositionSync(4);
    _file.writeFromSync(size.buffer.asUint8List());
    size.setUint32(0, _bytes, Endian.little);
    _file.setPositionSync(40);
    _file.writeFromSync(size.buffer.asUint8List());
    _file.closeSync();
  }
}

/// What the app needs to know about a decoded track.
typedef TrackAudio = ({
  int sampleRate,
  int channels,
  int frames,
  Float32List min,
  Float32List max,
});

/// Frames summarized by one waveform bucket.
const framesPerPeak = 1024;

TrackAudio analyzeWav(String path) {
  final reader = WavReader.open(path);
  try {
    final count = (reader.frames + framesPerPeak - 1) ~/ framesPerPeak;
    final low = Float32List(count);
    final high = Float32List(count);
    var bucket = 0;
    for (var at = 0; at < reader.frames; at += _chunk) {
      final level = summarizeWaveform(
        reader.read(at, _chunk),
        framesPerBucket: framesPerPeak,
        channels: reader.channels,
      );
      low.setAll(bucket, level.min);
      high.setAll(bucket, level.max);
      bucket += level.length;
    }
    return (
      sampleRate: reader.sampleRate,
      channels: reader.channels,
      frames: reader.frames,
      min: low,
      max: high,
    );
  } finally {
    reader.close();
  }
}

/// Writes [input] to [output] with a new [speed] and pitch.
///
/// The result has exactly `frames / speed` frames, so that positions in a
/// pitch shifted copy stay aligned with the original.
void renderWav(
  String input,
  String output, {
  double speed = 1,
  double semitones = 0,
}) {
  final reader = WavReader.open(input);
  final writer = WavWriter(
    output,
    sampleRate: reader.sampleRate,
    channels: reader.channels,
  );
  try {
    final wanted = (reader.frames / speed).round();
    final processor = TempoPitchProcessor(
      sampleRate: reader.sampleRate,
      channels: reader.channels,
      speed: speed,
      semitones: semitones,
    );
    void write(Float32List samples) {
      final room = (wanted - writer.frames) * reader.channels;
      if (room <= 0) return;
      writer.add(
        samples.length <= room
            ? samples
            : Float32List.sublistView(samples, 0, room),
      );
    }

    for (var at = 0; at < reader.frames; at += _chunk) {
      write(processor.add(reader.read(at, _chunk)));
    }
    write(processor.flush());
    final missing = wanted - writer.frames;
    if (missing > 0) writer.add(Float32List(missing * reader.channels));
  } finally {
    writer.close();
    reader.close();
  }
}

/// Writes frames [start] to [end] of [input] as a clip that loops cleanly.
void renderLoopWav(String input, String output, int start, int end) {
  final reader = WavReader.open(input);
  try {
    final to = math.min(end, reader.frames);
    final from = math.max(0, math.min(start, to - 1));
    final fade = reader.sampleRate ~/ 100;
    final first = math.max(0, from - fade);
    final slab = reader.read(first, to + fade - first);
    final loop = renderLoop(
      slab,
      LoopRegion(start: from - first, end: to - first),
      crossfadeFrames: fade,
      channels: reader.channels,
    );
    final writer = WavWriter(
      output,
      sampleRate: reader.sampleRate,
      channels: reader.channels,
    );
    writer.add(loop);
    writer.close();
  } finally {
    reader.close();
  }
}

/// A short practice tune made from sine waves: an A4 reference tone, then a
/// scale up and down.
void writeSampleTune(String path) {
  const rate = 44100;
  const notes = [
    440.0, 261.63, 293.66, 329.63, 349.23, 392.0, 440.0, 493.88, 523.25, //
    493.88, 440.0, 392.0, 349.23, 329.63, 293.66, 261.63,
  ];
  const length = rate ~/ 2;
  final writer = WavWriter(path, sampleRate: rate, channels: 1);
  for (final hz in notes) {
    final samples = Float32List(length);
    for (var i = 0; i < length; i++) {
      final envelope = math.min(1, math.min(i, length - i) / 600);
      final w = 2 * math.pi * hz * i / rate;
      samples[i] = envelope * (0.35 * math.sin(w) + 0.1 * math.sin(2 * w));
    }
    writer.add(samples);
  }
  writer.close();
}
