# bt-hid: research and plan

Status: research and plan only. Nothing is built yet; building waits on Harshal's go-ahead.
Date: 2026-12-27.

Goal: one Android app (no root, no USB gadget mode) that makes the phone act as any Bluetooth HID
device (keyboard, mouse, touchpad, gamepad, media keys, and more) for Windows, macOS, Linux,
Android / Android TV and iPad, with no software on the host, and that manages several hosts.

---

## 1. Short version

1. **Android gives us `BluetoothHidDevice`** (Android 9 / API 28+). The phone registers one HID
   "app" with an SDP record and a report descriptor, then connects to a paired host and sends
   input reports. No root, no host software. Every open-source app in section 8 uses it.
2. **Classic Bluetooth HID is one host at a time.** The Android stack keeps a single HID
   connection (`hd_cb.device` in `stack/hid/hidd_conn.cc`) and rejects a second incoming one.
   Only one app on the phone can hold the HID registration at all (`register_app` returns BUSY).
   So "connected to my PC, Mac and TV at the same time over Classic" is **not possible**.
   What is possible: keep all hosts paired and **switch between them in about 1 to 3 seconds**
   (to be measured on a real phone).
3. **BLE (HID over GATT, "HOGP") can serve several hosts at once.** The phone runs a GATT server
   with the HID service (0x1812); several centrals can connect, and the app can send reports to
   each one separately. An Apache-2.0 project (BLE_HID_EXAMPLE) ships this with per-host routing
   and shows it working on Windows. It's less proven on macOS, iPad and Android TV, so it's
   the experimental path.
4. **Proposed design: hybrid.** Every saved host has a transport. One host at a time over Classic
   (most compatible), plus any number of hosts at once over BLE (experimental). Each connection
   picks its own role in the UI (keyboard, touchpad, gamepad, remote...), because one composite
   descriptor covers every type.
5. **The descriptor is effectively frozen once a host pairs.** Hosts cache it. Changing it means
   "forget device and pair again" on that host, and unregistering the app can force a re-pair on
   macOS. So v1 ships one rich composite descriptor and never unregisters during normal use.
6. **Things no app can do without root:** pretend to be an Xbox / DualSense / Switch controller
   (vendor and product IDs come from the phone's own Device ID record, which apps can't set),
   change the phone's Bluetooth class (hosts see "a phone", so the phone must start the
   connection), or work on ROMs where the OEM disabled the HID Device profile.
7. **Stack: Flutter for the UI, Kotlin for everything Bluetooth.** A Kotlin foreground service
   owns the connection; Flutter talks to it over typed platform channels (Pigeon). Reasons in
   section 9.

---

## 2. What the Android API offers

`android.bluetooth.BluetoothHidDevice`, API 28+.

| Piece | What it does |
|---|---|
| `getProfileProxy(ctx, listener, BluetoothProfile.HID_DEVICE)` | Gets the proxy. Returns nothing useful on ROMs that disabled the profile. |
| `registerApp(sdp, inQos, outQos, executor, callback)` | Publishes our SDP record: name, description, provider, subclass, **report descriptor**. One app system-wide. |
| `connect(device)` / `disconnect(device)` | Phone starts or drops the HID link to a paired host. |
| `sendReport(device, id, data)` | Sends an input report (keyboard, mouse, gamepad...). |
| `replyReport`, `reportError` | Answer the host's GET_REPORT. |
| `Callback.onAppStatusChanged` | Registration gained or lost (another HID app took it, BT toggled). |
| `Callback.onConnectionStateChanged` | Host connected or dropped. |
| `Callback.onGetReport / onSetReport / onSetProtocol` | Host asks for state, sets LEDs (Caps Lock), switches boot/report protocol. |
| `Callback.onInterruptData` | Output reports from host: keyboard LEDs, rumble. |
| `unregisterApp()` | Removes the SDP record. Avoid except on explicit "stop": macOS treats it as a new device. |

Pairing and discovery are the normal `BluetoothAdapter` APIs: `ACTION_REQUEST_DISCOVERABLE`
intent, `createBond`, bonded device list.

**BLE path:** `BluetoothGattServer` + `BluetoothLeAdvertiser`. We define the HID service
(0x1812: HID Information, Report Map, Report characteristics with Report Reference descriptors,
Protocol Mode, Control Point), Battery service (0x180F) and Device Information (0x180A), with
encrypted read/write so the host bonds. Reports go out with
`notifyCharacteristicChanged(device, char, false, value)` per device, which is what makes
per-host routing possible.

### Permissions and Android rules

| Need | Permission / rule |
|---|---|
| Talk to paired hosts, register HID | `BLUETOOTH_CONNECT` (runtime, Android 12+) |
| Be discoverable, BLE advertising | `BLUETOOTH_ADVERTISE` (runtime, 12+) |
| Scan for hosts | `BLUETOOTH_SCAN` with `neverForLocation` (runtime, 12+) |
| Android 9 to 11 | `BLUETOOTH`, `BLUETOOTH_ADMIN` (maxSdk 30), location for scanning |
| Keep the link with the screen off | Foreground service, type `connectedDevice`, `FOREGROUND_SERVICE_CONNECTED_DEVICE` (14+) |
| Show the ongoing notification | `POST_NOTIFICATIONS` (runtime, 13+) |

minSdk 28, targetSdk latest.

---

## 3. Hard limits (and what we do about each)

| Limit | Source | What we do |
|---|---|---|
| One Classic HID connection at a time | AOSP `hidd_conn.cc`: single `hd_cb.device`, second CTRL channel rejected | Fast host switching; BLE for true parallel hosts |
| One HID app per phone | `btif_hd.cc` `register_app` returns BUSY | Detect and tell the user which situation they're in; re-register on `onAppStatusChanged` |
| Host caches the descriptor | Seen by phonekb, PocketPad, Tether | One composite descriptor, versioned; a version bump tells the user to re-pair |
| `unregisterApp` makes macOS re-pair | Tether README | Stay registered across host switches; unregister only on "Stop service" |
| Phone shows as a phone (class of device) | PocketPad README; apps can't set CoD | Phone always starts the connection ("Connect" in our app), not the host |
| No VID/PID control | Device ID record belongs to the OS | Generic HID gamepad only. No XInput on Windows, no Apple GameController |
| OEMs can disable HID Device | Kontroller, Bluke, phonekb all note this | Check on first launch and say so plainly |
| No USB HID without root | USB gadget needs configfs | Out of scope, as agreed |
| Latency | BT Classic HID polling ~ 7.5 to 15 ms | Send on change, coalesce pointer moves every 4 to 8 ms, low-latency QoS |

---

## 4. Multiple connections: the options

**A. Classic, fast switching (MVP).**
All hosts stay paired. The app keeps the HID registration up, and "switch to Mac" means
`disconnect(PC)` then `connect(Mac)`. Works with every host that takes Bluetooth keyboards.
One host at a time. Switching time to be measured; other apps report a second or two.

**B. BLE HOGP, many hosts at once (phase 2, experimental).**
GATT server with the HID service; advertise, let several hosts connect and bond, and send each
host its own reports. Example: phone is a gamepad for the TV while it's a touchpad for the
laptop. Proven by BLE_HID_EXAMPLE on Windows with several hosts. Unknowns to test: macOS,
iPadOS, Android TV and Linux acceptance of an Android phone as a BLE HID; Android can't set
the GAP Appearance, so some hosts may show a generic icon; whether a host that already
paired the phone over Classic gets confused by the same phone over BLE (we'll keep each host
on one transport).

**C. Hybrid (target).**
One Classic host active plus N BLE hosts in parallel. The host list shows transport per host
and lets the user pick when pairing. This is the closest workable version of "connected to
everything at once".

---

## 5. What works on which host

Classic HID, generic descriptors, from the reference projects' notes and platform docs.
"Test" means nobody in the references has confirmed it; we must try it.

| Host | Keyboard | Mouse / scroll | Media keys | Gamepad | Notes |
|---|---|---|---|---|---|
| Windows 10/11 | Yes | Yes | Yes | DirectInput, Raw Game Controller, SDL, Steam, browsers. **Not XInput** | XInput-only games need Steam Input. Phone must start the connection. |
| macOS | Yes (Tether, android-bt-remote) | Yes | Mostly (Tether adds F-key fallback) | SDL, Steam, browsers via IOHID. **Not Apple's GameController framework** | Bluke lists macOS as unsupported; others say it works. Test early. |
| Linux | Yes | Yes | Yes | Yes (hid-generic, evdev, SDL) | Most open host. |
| Android / Android TV / Google TV | Yes | Yes | Yes | Yes (Android maps generic gamepads) | Good target for gamepad + remote. |
| iPadOS / iOS 13.4+ | Yes | Yes (pointer) | Partly | **No** (only MFi, Xbox, PlayStation, Switch) | Keyboard and touchpad only. |
| ChromeOS | Yes | Yes | Yes | Yes | |

---

## 6. Everything HID that we can implement

One composite report descriptor with report IDs. v1 set:

| ID | Device | Payload | Notes |
|---|---|---|---|
| 1 | Keyboard | modifiers, reserved, 6 keys | Boot-style 6KRO, widest support. LED output report (Caps/Num/Scroll) for feedback. |
| 2 | Mouse | 5 buttons, X/Y 16-bit, wheel, horizontal pan | Touchpad, air mouse, trackpoint all map to this. |
| 3 | Consumer control | one 16-bit usage | Play/pause, volume, brightness, browser back/home, app launch. |
| 4 | System control | power, sleep, wake | |
| 5 | Gamepad | 16 buttons, hat, 4 stick axes, 2 analog triggers | Triggers as Brake/Accelerator, like PocketPad. Racing wheel and flight stick reuse this. |

Later (each needs a descriptor version bump, so one re-pair):

| Device | Value | Caveat |
|---|---|---|
| Digitizer / pen (absolute) | Drawing tablet, absolute touch | Works on Windows, Android; macOS limited |
| Absolute mouse | Tap a spot on a mirrored screen | Host-dependent |
| NKRO keyboard bitmap | Many keys at once | Some boot-protocol hosts ignore it |
| Second gamepad | Two players from one phone | Hosts may merge them |
| Battery strength | Host shows phone battery | Small win |
| Rumble (output report) | Vibrate on host request | Few hosts send it to generic pads |
| Windows Precision Touchpad | Native gestures on Windows | Needs a certification feature report; uncertain |

Not possible: Xbox/DualSense/Switch identity, Apple Magic Trackpad gestures, anything needing
host drivers.

Text typing: HID only sends key codes for a keyboard layout. We send the code for the host's
layout (US first, more later); non-Latin text needs the host's own input method.

---

## 7. App design

### Screens

1. **Hosts**: paired hosts with OS icon, transport (Classic or BLE), state (connected, idle,
   unreachable), and the role last used. Tap to connect or switch. "Add host" runs pairing with
   step-by-step instructions per OS.
2. **Control**: tabs for Touchpad, Keyboard, Gamepad, Remote (media + D-pad), switchable per host.
   Host switcher always on top.
3. **Settings**: pointer speed and acceleration, scroll direction, haptics, keep screen on,
   keyboard layout, gamepad layout editor (later).

Feel: Material 3, dark-first, 120 Hz animations, haptic feedback on every press,
edge-to-edge, landscape gamepad.

### Architecture

```
Flutter (Dart)                         Android (Kotlin)
--------------------------------       ---------------------------------------------
UI screens, gestures, layouts   <-->   Pigeon API (typed MethodChannel + EventChannel)
input encoders (touch -> deltas)        |
host list state (Riverpod)              HidService  (foreground, connectedDevice)
                                          ├─ ClassicTransport  (BluetoothHidDevice)
                                          ├─ BleTransport      (GattServer, phase 2)
                                          ├─ ReportEncoder     (descriptor + report bytes)
                                          ├─ PointerCoalescer  (4-8 ms, sub-pixel carry)
                                          └─ HostStore         (Room/DataStore: hosts, roles)
```

Rules:

- Bluetooth lives only in the service, so it survives screen-off and the UI closing.
- Touch to report: Dart sends small typed messages ("move dx, dy", "key down 0x04");
  Kotlin builds the bytes, coalesces pointer moves and sends on a dedicated thread.
- Send on change; drop duplicate reports; release every held key/button on disconnect or
  window focus loss, so nothing gets stuck down.
- Stay registered; re-register with backoff if the registration is lost.

---

## 8. Open-source projects to borrow from

License matters: Apache/MIT code can be copied with attribution; GPL/AGPL code is reference
only, unless we're willing to license this app the same way.

| Project | License | Why look at it |
|---|---|---|
| [ginkage/wearmouse](https://github.com/ginkage/wearmouse) | Apache-2.0 | Google engineer's original `BluetoothHidDevice` sample. Clean registration, pairing and connection code. |
| [raghavk92/Kontroller](https://github.com/raghavk92/Kontroller) | Apache-2.0 | Kotlin keyboard + mouse, ~260 stars. Pairing flow, OEM notes. |
| [linxun314/phonekb](https://github.com/linxun314/phonekb) | Apache-2.0 | Keyboard + mouse + consumer + gamepad in one descriptor with 4 report IDs; 4 ms coalescing; good FAQ on re-pairing and XInput. Java. |
| [04Alek04/BLE_HID_EXAMPLE](https://github.com/04Alek04/BLE_HID_EXAMPLE) | Apache-2.0 | **BLE HOGP with several hosts at once**, per-host routing, gamepad, digitizer, battery. Our phase 2 reference. |
| [kshoji/BLE-HID-Peripheral-for-Android](https://github.com/kshoji/BLE-HID-Peripheral-for-Android) | Apache-2.0 | Classic BLE HID GATT server (keyboard, mouse, joystick). Older but small and readable. |
| [ralismark/bluehid](https://github.com/ralismark/bluehid) | Apache-2.0 | Small proof of concept. |
| [PurBlu/Tether](https://github.com/PurBlu/Tether) | MIT | **Flutter + Kotlin**, macOS focus. Pointer pipeline (sub-pixel accumulator), reconnect policy, the "never unregister" lesson. Closest to our stack. |
| [Dathaze20/PocketPad](https://github.com/Dathaze20/PocketPad) | MIT | Gamepad descriptor with analog triggers, subclass choice, stuck-button handling, very good write-up. |
| [Raheedpasha10/Controller](https://github.com/Raheedpasha10/Controller) | MIT | macOS gamepad. Claims DualSense/Xbox profiles; doubtful without VID/PID control, verify before trusting. |
| [arnav-kr/Bluke](https://github.com/arnav-kr/Bluke) | AGPL-3.0 | Most polished feature set (keyboard, trackpad, gamepad, remote, Material You). Reference for UX only. |
| [jqssun/android-bt-remote](https://github.com/jqssun/android-bt-remote) | GPL-3.0 | Broadest host list (macOS, iOS, tvOS, Windows, Linux). Reference only. |
| [Fabi019/hid-barcode-scanner](https://github.com/Fabi019/hid-barcode-scanner) | GPL-3.0 | Keyboard layouts for typing text on many locales. Reference only. |
| [4zyz4/GKME](https://github.com/4zyz4/GKME) | GPL-3.0 | Gamepad + keyboard/mouse. Reference only. |
| [Gigahawk/flutter_bthid](https://github.com/Gigahawk/flutter_bthid) | unclear | Tiny Flutter plugin around the API; shows the channel shape. |

Specs: Bluetooth HID Profile 1.1, HID over GATT Profile 1.0, USB HID Usage Tables (for usage
codes), Microsoft "DirectInput and XUSB devices" (why XInput can't work).

---

## 9. Stack choice

**Flutter UI + Kotlin native layer.**

- All Bluetooth code has to be Kotlin anyway; there's no mature Flutter plugin for HID Device.
- Flutter gives fast iteration on a custom, animated UI (touchpad, gamepad layouts, keyboard)
  that runs at the screen's refresh rate.
- The platform-channel hop costs well under a millisecond per message; pointer moves get
  coalesced in Kotlin anyway, so it doesn't add visible lag.
- Tether shows this exact split working.

The honest alternative is **Kotlin + Jetpack Compose only**: one language, no channel, slightly
lower latency, and Android-only is the plan anyway. Flutter wins if you prefer Dart, want to
reuse UI later, or want the custom-drawn controls to look the same everywhere. Either works;
Flutter is my pick because you leaned that way and nothing here rules it out.

Build: GitHub Actions builds a debug APK on every push (this session can't download the Android
SDK, so CI is the build machine). Tooling: Flutter stable, Kotlin, Pigeon, Riverpod, Gradle
version catalog.

---

## 10. MVP plan

**Phase 1: MVP (Classic)**
1. Project skeleton: Flutter app, Kotlin service, Pigeon API, CI building the APK.
2. Support check on first launch: profile available? permissions? another HID app holding it?
3. Composite descriptor v1 (keyboard, mouse, consumer, system, gamepad).
4. Hosts screen: pair new host (discoverable + guide), list, connect, disconnect, switch, forget.
5. Touchpad: move, tap, two-finger scroll and right-click, drag, sensitivity.
6. Keyboard: full layout with modifiers, Fn row, arrows, shortcuts, text field that types out.
7. Gamepad: two sticks, D-pad, face buttons, bumpers, analog triggers, start/select/home.
8. Remote: media keys, volume, D-pad + OK + back for TVs.
9. Foreground service with notification (current host, switch, disconnect).
10. Docs: per-OS pairing steps, known limits.

**Phase 2: many hosts at once**
11. BLE HOGP transport, per-host role and routing, hybrid host list.
12. Measure Classic switch time; tune.

**Phase 3: more devices and polish**
13. Digitizer/pen, absolute mouse, NKRO, battery, rumble, layout editor, keyboard layouts,
    macros, haptics tuning.

---

## 11. Unknowns to settle on real hardware

The session that writes code can't run a phone, so these need your phone and hosts:

- Does your phone's ROM expose the HID Device profile? (Some do not.)
- Classic switch time between two hosts.
- macOS: keyboard and mouse pairing and reconnect (references disagree).
- BLE HOGP from an Android phone on macOS, iPad, Android TV, Linux.
- Composite descriptor with a gamepad: does any host hide the keyboard/mouse because of it?

---

## 12. Trackpad gestures (added after v0.1.0)

The app's descriptor (version 2) adds a multi-touch touchpad collection in the
Windows Precision Touchpad layout: five contacts (confidence, tip, contact ID, X, Y),
scan time, contact count and a button, plus the feature reports hosts read before
using it: contact count maximum and pad type, Microsoft's default 256-byte
certification blob, input mode and selective reporting. The same layout is what
Linux `hid-multitouch` (Win8 group, detected from the blob's usage), Android and
ChromeOS expect.

A host that wants multi-touch writes input mode 3. The app watches for that write:
when it happens, the touchpad streams raw finger positions and the host's own
driver does pointer, tapping, scrolling, pinch and 3/4-finger gestures. When it
doesn't (macOS, iPad, older hosts), the phone-side touchpad stays in charge and
turns 3/4-finger swipes and pinch into that system's keyboard shortcuts.

| Host | Real touchpad over Bluetooth | Fallback shortcuts |
|---|---|---|
| Windows 10/11 | Likely. Microsoft documents USB, I2C and SPI; Bluetooth precision touchpads exist (for example Brydge keyboards), but this is unverified with a phone. | Task view, show desktop, switch app, switch desktop, zoom |
| Linux | Expected (`hid-multitouch` binds any bus). GNOME and KDE gestures then work through libinput. | GNOME overview and workspaces, zoom |
| Android / Android TV | Expected on Android 14+ (touchpad gestures); older versions treat it as a pointer. | Home, back, recents, notifications |
| ChromeOS | Expected. | Switch app |
| macOS | No: macOS gestures only come from Apple trackpads. | Mission Control, app windows, spaces, zoom |
| iPad | No: same as macOS. | Home, search, app switcher, zoom |

Hosts cache the descriptor at pairing time, so a host paired with an older build
must forget the phone and pair again. The app tracks which descriptor version each
host paired with and says so on the touchpad.
