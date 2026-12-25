# Slow Down Music

Open-source app by SanglimSoft for iOS and Android. 한국어 이름: 음악 속도 & 음정

Practice with your own music files: slow them down without changing the pitch and repeat the hard parts. No ads, no account, no network use; everything stays on the device.

- Open mp3, m4a, wav and flac files (DRM-protected files are not supported)
- Speed 25-200 % with the pitch kept, pitch shift of -12 to +12 semitones
- Waveform, A-B loop with fine adjustment, several saved sections per song
- Speed practice: change the speed a step every few repetitions
- Settings remembered per song, background and lock screen playback
- Export the song or the looped section at the chosen speed and pitch as WAV
- English and Korean

- `lib/` — the Flutter app
- `packages/musictempo_core/` — the logic, in pure Dart

Files are decoded to WAV by the system codecs (`AVAudioFile`, `MediaCodec`) and kept in the app folder. Speed is handled by the platform player; pitch, loop clips and export are rendered by the core package.

| Songs | Player | Sections |
|---|---|---|
| <img src="docs/home.png" width="240" alt="Songs with their saved speed"> | <img src="docs/player.png" width="240" alt="Waveform with speed and pitch controls"> | <img src="docs/sections.png" width="240" alt="Saved practice sections"> |

## Build

```sh
flutter pub get
flutter run
flutter test
```

## License

Apache-2.0. The SanglimSoft name, the app name and the icons are not included; see `NOTICE`.
