# Kignit (ቅኝት)

Ethiopian Kignit (ቅኝት) detector and chromatic tuner for kirar and begena mezmurs, built with Flutter for Android.

## Features

- **Detector**: Live microphone listening (raw mic with AEC/noise suppression/AGC disabled), live pitch & RMS input meter, 12-pitch histogram, and audio file upload (`mp3`, `m4a`, `aac`, `wav`, `ogg`, `flac`) with waveform preview and 120s segment cropping.
- **ቅኝቶች Reference**: Interactive tonic selector (`C`–`B` / `ዶ`–`ሲ`) and all 6 Ethiopian modal scales (`Tizita Major/Minor`, `Bati Major/Minor`, `Ambassel`, `Anchihoye`) with scale pills and 12-semitone chromatic strips.
- **Chromatic Tuner**: Real-time YIN pitch detection with semicircular cents gauge, note hysteresis, cents deviation, and Hz readout.
- **History**: Persistent local detection history grouped by date with expandable top-5 match breakdowns.
- **Bilingual & Dual Theme**: Full English and Amharic (`አማርኛ`) support plus Light and Dark themes.

## Development

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```
