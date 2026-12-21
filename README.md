# DPS TODO

A local-first Flutter task manager with priorities, categories, carry-forward prompts for overdue tasks, recurring schedules, local reminder notifications, and Excel (`.xlsx`) import/export. All data is stored on-device with no login required.

## Supported Platforms

- Android
- iOS
- macOS
- Web

> Windows notification plugin wiring is disabled in the local `third_party/flutter_local_notifications` override.

## Getting Started

Install dependencies:

```bash
flutter pub get
```

Run the app on a connected device or emulator:

```bash
flutter run
```

## Checks & Tests

Run static analysis:

```bash
flutter analyze
```

Run the test suite:

```bash
flutter test
```

## Google Sheets Sync

Enter the HTTPS Google Apps Script Web App URL and secret token in **Settings**.
The token is stored using secure storage and is never supplied at build time.
The URL must use `script.google.com`; native clients only follow HTTPS
redirects to Google Apps Script hosts. Browser sync is unavailable because its
redirect behavior cannot be safely constrained.

## Android Release Signing

Generate a release keystore outside this repository. `keytool` prompts for the
passwords without putting them in shell history:

```powershell
keytool -genkeypair -v -keystore "$HOME\dps-todo-release.jks" `
  -alias dps-todo -keyalg RSA -keysize 4096 -validity 10000
```

Create `android/key.properties` locally (it is git-ignored) and set the
passwords you chose:

```properties
storeFile=C:/Users/<your-user>/dps-todo-release.jks
storePassword=<your-store-password>
keyAlias=dps-todo
keyPassword=<your-key-password>
```

Keep a secure backup of the keystore and its passwords. Release builds fail
when this signing configuration is missing; they never use the debug key.
