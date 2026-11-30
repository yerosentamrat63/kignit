# Kignit (ቅኝት)

Ethiopian Kignit (ቅኝት) detector and chromatic tuner for kirar and begena mezmurs, built with Flutter for Android.

- **Web App (iOS & PC):** [https://kignit.vercel.app](https://kignit.vercel.app) ([source](https://github.com/yerosentamrat63/kignit-web))

## Download & Install (Android)

Download the latest APK from the **[Releases page](https://github.com/yerosentamrat63/kignit/releases/latest)** (Android 7.0+):

1. Download **`Kignit-v1.0.0-arm64-v8a.apk`** (recommended for most modern Android phones, ~8.7 MB) — or **`Kignit-v1.0.0-universal.apk`** if you aren't sure which CPU your phone uses.
2. Open the downloaded `.apk` file on your phone and allow **Install unknown apps** if prompted.
3. If Google Play Protect asks to verify the app, tap **More details → Install anyway**.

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
