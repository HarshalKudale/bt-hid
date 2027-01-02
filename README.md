# bt-hid

[![CI](https://github.com/HarshalKudale/bt-hid/actions/workflows/android.yml/badge.svg)](https://github.com/HarshalKudale/bt-hid/actions/workflows/android.yml)
[![Release](https://img.shields.io/github/v/release/HarshalKudale/bt-hid?display_name=tag&include_prereleases)](https://github.com/HarshalKudale/bt-hid/releases)
[![Downloads](https://img.shields.io/github/downloads/HarshalKudale/bt-hid/total)](https://github.com/HarshalKudale/bt-hid/releases)
[![Stars](https://img.shields.io/github/stars/HarshalKudale/bt-hid?style=flat)](https://github.com/HarshalKudale/bt-hid/stargazers)
[![Ko-fi](https://img.shields.io/badge/Ko--fi-buy_me_a_coffee-FF5E5B?logo=ko-fi&logoColor=white)](https://ko-fi.com/codewrath)
[![GitHub Sponsors](https://img.shields.io/badge/GitHub_Sponsors-sponsor-EA4AAA?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/HarshalKudale)

Android app that turns a phone into Bluetooth HID devices (keyboard, touchpad/mouse, gamepad,
media remote and more) for Windows, macOS, Linux, Android / Android TV and iPad. No software on
the host, no root.

![BT HID: your phone is the keyboard, mouse and gamepad](docs/images/banner.png)

## Screenshots

<p>
  <img src="docs/images/devices.png" width="19%" alt="Devices screen with a connected computer">
  <img src="docs/images/touchpad.png" width="19%" alt="Touchpad with air mouse and mouse buttons">
  <img src="docs/images/keyboard.png" width="19%" alt="Keyboard with modifiers, arrows and function keys">
  <img src="docs/images/remote.png" width="19%" alt="TV remote with D-pad and media controls">
  <img src="docs/images/gamepad.png" width="19%" alt="Landscape gamepad with two sticks, D-pad and buttons">
</p>

Research and plan: [docs/research-and-plan.md](docs/research-and-plan.md).

## Status: phase 1 (Classic Bluetooth)

| Part | State |
|---|---|
| HID registration, one composite descriptor (keyboard, mouse, media, system, gamepad) | Built |
| Foreground service that keeps the link up with the screen off | Built |
| Devices: status card, guided pairing per OS, connect with automatic retries, one-tap switching, reconnect on start, fix-it guide when a host refuses | Built |
| Touchpad: move with acceleration, tap / two-finger / three-finger click, two-finger scroll, tap-and-hold drag, buttons, hold-to-use gyro air mouse | Built |
| Keyboard: type-through text field, modifiers, F1-F12, arrows, navigation keys, PC and Mac shortcuts, Caps Lock light | Built |
| Gamepad: full-screen landscape, two sticks with dead zone, D-pad, A B X Y, bumpers, triggers, Start/Select/Home, stick clicks | Built |
| Remote: TV D-pad, OK, back, home, media, volume (hold to repeat), brightness, presenter keys, sleep, wake, power off | Built |
| Snippets: saved text and URLs typed in one tap, optional Enter after, "send once" box with paste, typing speed for slow hosts, Stop while typing | Built |
| Keep awake: mouse nudge or Shift tap when idle for 30 s to 4 min, runs in the background | Built |
| Several hosts connected at once (BLE HID over GATT) | Phase 2 |

Snippets and keep awake only use the keyboard and mouse reports
that already exist. The report descriptor is pinned by a unit test
(`UnchangedProfileTest`), so a change to it fails CI.

Tried on one phone so far (Xiaomi 14, Android 16). It connects to a Linux (BlueZ 5.88) host and reconnects after
a dropped link, a Bluetooth restart and an app restart. Other hosts are untested. See "Testing" below.

BlueZ drops the phone at once, with `Could not parse HID SDP record` in its log, if it last read the
phone's services while the app was not running. To fix it without pairing again, keep the app open,
disconnect and connect the phone from the computer. The app then reopens the link by itself.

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
| `android/.../TextTyper.kt` | Paced, stoppable typing for snippets |
| `android/.../KeepAwake.kt` | Idle nudges so the host doesn't sleep |
| `android/.../MainActivity.kt` | Platform channels to Flutter |
| `lib/hid/` | Dart side of the channel and HID usage codes |
| `lib/ui/` | Screens |
| `lib/logic/` | Pointer curve and gamepad state (unit tested) |
| `lib/text/` | Snippet store and typing helpers (unit tested) |
