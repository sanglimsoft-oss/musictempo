# musictempo_core

Core logic of the SanglimSoft Slow Down Music app, in pure Dart with no dependencies.

- Time stretching (WSOLA) from 25 % to 200 % speed with unchanged pitch, streaming, stereo phase preserved
- Pitch shifting by up to 12 semitones, independent of speed (windowed-sinc resampling)
- A-B loops: several per track, fine adjustment, zero-crossing snap, seam crossfade, position math
- Speed practice: raise (or lower) the speed every few repetitions
- Waveform min/max pyramids, and 16-bit / float WAV reading and writing

```dart
import 'dart:io';

import 'package:musictempo_core/musictempo_core.dart';

void main() {
  final audio = decodeWav(File('song.wav').readAsBytesSync());
  final slow = changeSpeedAndPitch(
    audio.samples,
    sampleRate: audio.sampleRate,
    channels: audio.channels,
    speed: 0.75,
    semitones: -2,
  );
  File('slow.wav').writeAsBytesSync(
    encodeWav(WavAudio(
      sampleRate: audio.sampleRate,
      channels: audio.channels,
      samples: slow,
    )),
  );
}
```

For playback, use `TempoPitchProcessor`: call `add` with each chunk and `flush` at the end.

## Limits

- The package produces samples; decoding compressed formats and playing audio are up to your app.
- WSOLA works well on single instruments and speech. Dense mixes and drum hits can smear or double, especially at very low speeds.
- Changing speed or pitch mid-stream takes effect on audio that is not yet processed.
- Processing is synchronous; run long clips off the UI thread.

## License

Apache-2.0. The SanglimSoft name, app names and icons are not included; see `NOTICE`.
