# bt-hid

Android app that turns a phone into Bluetooth HID devices (keyboard, touchpad/mouse, gamepad,
media remote and more) for Windows, macOS, Linux, Android / Android TV and iPad. No software on
the host, no root.

Research and plan: [docs/research-and-plan.md](docs/research-and-plan.md).

## Status: phase 1 (Classic Bluetooth)

| Part | State |
|---|---|
| HID registration, one composite descriptor (keyboard, mouse, media, system, gamepad) | Built |
| Foreground service that keeps the link up with the screen off | Built |
| Devices: status card, guided pairing per OS, connect with automatic retries, one-tap switching, reconnect on start, fix-it guide when a host refuses | Built |
| Touchpad: move with acceleration, tap / two-finger / three-finger click, two-finger scroll, tap-and-hold drag, buttons, hold-to-use gyro air mouse | Built |
| Trackpad gestures: real multi-touch touchpad (Windows Precision Touchpad layout) that hosts turn on themselves; otherwise 3/4-finger swipes and pinch send that system's shortcuts | Built (descriptor v2: pair again) |
| Keyboard: type-through text field, modifiers, F1-F12, arrows, navigation keys, PC and Mac shortcuts, Caps Lock light | Built |
| Gamepad: full-screen landscape, two sticks with dead zone, D-pad, A B X Y, bumpers, triggers, Start/Select/Home, stick clicks | Built |
| Remote: TV D-pad, OK, back, home, media, volume (hold to repeat), brightness, presenter keys, sleep, wake, power off | Built |
| Several hosts connected at once (BLE HID over GATT) | Phase 2 |

Nothing has been tried on a real phone yet. See "Testing" below.

## Getting the APK

Every push and pull request builds a release APK in GitHub Actions (`Android APK` workflow):

- **Pull requests and any run:** open the run under Actions and download the `bt-hid-apk` artifact (a zip with the APK).
- **main:** each merge also publishes a `nightly` pre-release with the APK attached.
- **Tags `v*`:** publish a normal release.

CI signs with a test key kept in `android/ci/` so each build installs over the last one. Before
any public or store release, add a real key as repository secrets (`BTHID_KEYSTORE_BASE64`,
`BTHID_KEYSTORE_PASSWORD`, `BTHID_KEY_ALIAS`, `BTHID_KEY_PASSWORD`); the workflow then uses it
instead. Switching keys means uninstalling the test build once.

Requires Android 9 or newer, and a phone whose software includes the Bluetooth HID Device
profile (the app tells you on first launch if it doesn't).

## Testing

1. Install, open, allow "Nearby devices" and notifications.
2. Devices tab → Add device, pick the system, and pair from the computer or TV while the app shows the phone as visible.
3. The app connects by itself once pairing finishes, retrying a few times because some hosts (Linux) need a moment after pairing.
4. A device paired with the phone before the app was set up may refuse it as a keyboard. Remove the pairing on both sides and pair again from Add device; the in-app "How to fix" guide has the steps per OS.
5. Try each tab. Pair a second host and tap it to switch.

Things to report: phone model and Android version, host and OS version, what worked, and for
anything that didn't, what you saw.

## Build locally

```bash
flutter pub get
flutter analyze && flutter test
flutter build apk --release
```

Flutter 3.50 stable, JDK 17+, Android SDK. Bluetooth code lives in
`android/app/src/main/kotlin/com/harshalkudale/bthid/`; the UI is in `lib/`.

## Layout

| Path | What |
|---|---|
| `android/.../HidDescriptor.kt` | The composite HID report descriptor and report sizes |
| `android/.../HidController.kt` | Registration, connect/switch, report sending, pointer coalescing |
| `android/.../HidService.kt` | Foreground service and notification |
| `android/.../GyroMouse.kt` | Gyroscope air mouse |
| `android/.../MainActivity.kt` | Platform channels to Flutter |
| `lib/hid/` | Dart side of the channel and HID usage codes |
| `lib/ui/` | Screens |
| `lib/logic/` | Pointer curve and gamepad state (unit tested) |
