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
- **Kirar / Begena switch**: The hymn library and string extraction show under Begena, and ear training plays the chosen instrument.
- **Hymn library (Begena)**: Begena hymns with their string numbers, a reader, and setlists.
- **String extraction (Begena)**: Turns a recording into hymn-book string numbers with a small model that runs on the phone, and marks lines to check by ear. How it was made: [ml/begena](ml/begena/README.md).
- **Ear training**: Lessons for naming tones and telling the kignits apart.
- **History**: Persistent local detection history grouped by date with expandable top-5 match breakdowns.
- **Bilingual & Dual Theme**: Full English and Amharic (`አማርኛ`) support plus Light and Dark themes.

## Credits

The begena sound in ear training is cut from Alemu Aga's playing in [The Harp of King David](https://www.youtube.com/watch?v=5obSvevmoCM), a film by Vincent Moon and Jacob Kirkegaard (CC BY), and edited.

## Development

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

### Publishing an update

Kignit checks the latest GitHub release when it opens and offers any version newer than the installed one.

1. Raise **both** numbers in `pubspec.yaml`, e.g. `version: 1.1.0+2` to `version: 1.2.0+3`.
2. Run `flutter build apk --release --split-per-abi`, then `flutter build apk --release`.
3. Publish a GitHub release tagged `v1.2.0`. Name the files exactly like this, because the app looks for these names: `Kignit-v1.2.0-arm64-v8a.apk`, `Kignit-v1.2.0-armeabi-v7a.apk`, `Kignit-v1.2.0-universal.apk`. Attach the APKs before publishing.

Every release must be signed with the same key, or Android refuses the update. Drafts and pre-releases are not offered to users.

### Release signing

Google Play rejects builds signed with the debug key. Create a keystore once, back it up safely, and never commit it:

```powershell
keytool -genkeypair -v -keystore android/kignit-release.jks -alias kignit -keyalg RSA -keysize 2048 -validity 10000
```

Then create `android/key.properties` (git-ignored; `storeFile` is relative to `android/`):

```properties
storeFile=kignit-release.jks
storePassword=<your password>
keyAlias=kignit
keyPassword=<your password>
```

Without this file, release builds fall back to the debug key and print a warning.
