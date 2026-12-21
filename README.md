# KAPITAN POS

Offline-first Android Point of Sale for sari-sari stores, with the built-in
**Kapitan Natoy** assistant. Flutter + Dart, SQLite via Drift, Riverpod.

Status: see `STAGES.md`. This is **Stage 3 (Inventory)**.

## Replace the official photos
- Kapitan Natoy avatar: `assets/images/kapitan_natoy.png`
- App logo: `assets/images/kapitan_pos_logo.png`
- Launcher icon sources: `assets/images/app_icon.png`, `app_icon_foreground.png`
- Splash: `assets/images/splash_logo.png`

## Build on GitHub (no cable or local Flutter needed)
1. Create a private repo, push this folder to the `main` branch.
2. GitHub > Actions > "Build KAPITAN POS APK" runs automatically (or Run workflow).
3. Download `kapitan-pos-apk` from the finished run, unzip, install `app-release.apk`.

The workflow generates the Android project, runs Drift code generation,
analyzes, runs the tests, and builds the APK. If a step fails, open the log
and send me the error text.

## Build locally (optional)
```
flutter create --platforms=android --org com.kapitanpos --project-name kapitan_pos .
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart run flutter_launcher_icons
dart run flutter_native_splash:create
flutter test
flutter run
```
(`flutter create .` only adds the missing `android/` folder; run it once.)

## Project layout
```
lib/core          theme, constants, money (integer centavos), providers
lib/database      Drift tables + database + migrations
lib/repositories  store, settings, audit
lib/services      authentication (PIN hashing, login), setup, pos (cart, checkout, receipt)
lib/features      splash, setup, auth, shell, dashboard, pos, products, scanner, sales, settings, assistant
lib/shared        PIN pad, store form widgets
test/             unit + in-memory database tests
```
Money is always integer centavos. Never use double for prices.

## Camera permission
The CI workflow adds the CAMERA permission and sets the minimum Android version to 8.0 (API 26).
If you commit your own `android/` folder, add this to `AndroidManifest.xml`:
`<uses-permission android:name="android.permission.CAMERA"/>`
