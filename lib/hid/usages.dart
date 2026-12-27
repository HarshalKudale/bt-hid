/// HID usage codes from the USB HID Usage Tables.
abstract final class HidKey {
  static const a = 0x04;
  static const enter = 0x28;
  static const escape = 0x29;
  static const backspace = 0x2A;
  static const tab = 0x2B;
  static const space = 0x2C;
  static const capsLock = 0x39;
  static const f1 = 0x3A; // f1..f12 = 0x3A..0x45
  static const printScreen = 0x46;
  static const scrollLock = 0x47;
  static const pause = 0x48;
  static const insert = 0x49;
  static const home = 0x4A;
  static const pageUp = 0x4B;
  static const delete = 0x4C;
  static const end = 0x4D;
  static const pageDown = 0x4E;
  static const right = 0x4F;
  static const left = 0x50;
  static const down = 0x51;
  static const up = 0x52;
  static const menu = 0x65;

  static const leftCtrl = 0xE0;
  static const leftShift = 0xE1;
  static const leftAlt = 0xE2;
  static const leftGui = 0xE3;
  static const rightCtrl = 0xE4;
  static const rightShift = 0xE5;
  static const rightAlt = 0xE6;
  static const rightGui = 0xE7;

  static int letter(String c) => a + c.toLowerCase().codeUnitAt(0) - 'a'.codeUnitAt(0);
  static int fn(int n) => f1 + n - 1;
}

/// Modifier bits for [Hid.tap].
abstract final class Mod {
  static const ctrl = 0x01;
  static const shift = 0x02;
  static const alt = 0x04;
  static const gui = 0x08; // Windows key / Command
}

/// Consumer page usages (media and app control).
abstract final class Consumer {
  static const brightnessUp = 0x006F;
  static const brightnessDown = 0x0070;
  static const play = 0x00B0;
  static const pause = 0x00B1;
  static const fastForward = 0x00B3;
  static const rewind = 0x00B4;
  static const nextTrack = 0x00B5;
  static const prevTrack = 0x00B6;
  static const stop = 0x00B7;
  static const playPause = 0x00CD;
  static const mute = 0x00E2;
  static const volumeUp = 0x00E9;
  static const volumeDown = 0x00EA;
  static const menu = 0x0040;
  static const select = 0x0041;
  static const browser = 0x0196;
  static const calculator = 0x0192;
  static const search = 0x0221;
  static const home = 0x0223;
  static const back = 0x0224;
  static const forward = 0x0225;
}

/// Bits for [Hid.system].
abstract final class SystemBit {
  static const powerDown = 0;
  static const sleep = 1;
  static const wake = 2;
}

/// Gamepad button bits, in the order Linux and Android map generic HID gamepads
/// (BTN_SOUTH, BTN_EAST, C, BTN_NORTH, BTN_WEST, Z, TL, TR, TL2, TR2, SELECT,
/// START, MODE, THUMBL, THUMBR). Using this order gives correct labels on
/// Android TV and Linux; Windows and Steam let the user remap.
abstract final class PadButton {
  static const a = 0;
  static const b = 1;
  static const x = 3;
  static const y = 4;
  static const lb = 6;
  static const rb = 7;
  static const lt = 8;
  static const rt = 9;
  static const select = 10;
  static const start = 11;
  static const home = 12;
  static const l3 = 13;
  static const r3 = 14;
}
