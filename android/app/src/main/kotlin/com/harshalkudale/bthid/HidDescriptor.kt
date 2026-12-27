package com.harshalkudale.bthid

/**
 * One composite HID report descriptor for every device type the app offers.
 *
 * Hosts cache this descriptor when they pair. Changing it means the user has to
 * "forget" the phone on each host and pair again, so bump [VERSION] and tell the
 * user whenever these bytes change.
 *
 * Report IDs and payload sizes (without the ID byte):
 *  1 keyboard  8 bytes  modifiers, reserved, 6 key slots   (+ 1 byte LED output)
 *  2 mouse     7 bytes  buttons, x16, y16, wheel8, pan8
 *  3 consumer  2 bytes  one 16-bit usage
 *  4 system    1 byte   power, sleep, wake bits
 *  5 gamepad   9 bytes  16 buttons, hat, X Y Z Rz, brake, accelerator
 */
object HidDescriptor {
    const val VERSION = 1

    const val ID_KEYBOARD = 1
    const val ID_MOUSE = 2
    const val ID_CONSUMER = 3
    const val ID_SYSTEM = 4
    const val ID_GAMEPAD = 5

    val reportSizes = mapOf(
        ID_KEYBOARD to 8,
        ID_MOUSE to 7,
        ID_CONSUMER to 2,
        ID_SYSTEM to 1,
        ID_GAMEPAD to 9,
    )

    private val ints = intArrayOf(
        // ---- Keyboard (ID 1) ----
        0x05, 0x01,       // Usage Page (Generic Desktop)
        0x09, 0x06,       // Usage (Keyboard)
        0xA1, 0x01,       // Collection (Application)
        0x85, 0x01,       //   Report ID 1
        0x05, 0x07,       //   Usage Page (Keyboard/Keypad)
        0x19, 0xE0,       //   Usage Min (Left Control)
        0x29, 0xE7,       //   Usage Max (Right GUI)
        0x15, 0x00,       //   Logical Min 0
        0x25, 0x01,       //   Logical Max 1
        0x75, 0x01,       //   Report Size 1
        0x95, 0x08,       //   Report Count 8
        0x81, 0x02,       //   Input (Data, Var, Abs)  modifiers
        0x95, 0x01,       //   Report Count 1
        0x75, 0x08,       //   Report Size 8
        0x81, 0x01,       //   Input (Const)  reserved
        0x05, 0x08,       //   Usage Page (LEDs)
        0x19, 0x01,       //   Usage Min (Num Lock)
        0x29, 0x05,       //   Usage Max (Kana)
        0x95, 0x05,       //   Report Count 5
        0x75, 0x01,       //   Report Size 1
        0x91, 0x02,       //   Output (Data, Var, Abs)  LEDs
        0x95, 0x01,       //   Report Count 1
        0x75, 0x03,       //   Report Size 3
        0x91, 0x01,       //   Output (Const)  LED padding
        0x05, 0x07,       //   Usage Page (Keyboard/Keypad)
        0x19, 0x00,       //   Usage Min 0
        0x2A, 0xFF, 0x00, //   Usage Max 255
        0x15, 0x00,       //   Logical Min 0
        0x26, 0xFF, 0x00, //   Logical Max 255
        0x95, 0x06,       //   Report Count 6
        0x75, 0x08,       //   Report Size 8
        0x81, 0x00,       //   Input (Data, Array)  keys
        0xC0,             // End Collection

        // ---- Mouse (ID 2) ----
        0x05, 0x01,       // Usage Page (Generic Desktop)
        0x09, 0x02,       // Usage (Mouse)
        0xA1, 0x01,       // Collection (Application)
        0x85, 0x02,       //   Report ID 2
        0x09, 0x01,       //   Usage (Pointer)
        0xA1, 0x00,       //   Collection (Physical)
        0x05, 0x09,       //     Usage Page (Button)
        0x19, 0x01,       //     Usage Min 1
        0x29, 0x05,       //     Usage Max 5
        0x15, 0x00,       //     Logical Min 0
        0x25, 0x01,       //     Logical Max 1
        0x95, 0x05,       //     Report Count 5
        0x75, 0x01,       //     Report Size 1
        0x81, 0x02,       //     Input (Data, Var, Abs)  buttons
        0x95, 0x01,       //     Report Count 1
        0x75, 0x03,       //     Report Size 3
        0x81, 0x01,       //     Input (Const)  padding
        0x05, 0x01,       //     Usage Page (Generic Desktop)
        0x09, 0x30,       //     Usage (X)
        0x09, 0x31,       //     Usage (Y)
        0x16, 0x01, 0x80, //     Logical Min -32767
        0x26, 0xFF, 0x7F, //     Logical Max 32767
        0x75, 0x10,       //     Report Size 16
        0x95, 0x02,       //     Report Count 2
        0x81, 0x06,       //     Input (Data, Var, Rel)  X, Y
        0x09, 0x38,       //     Usage (Wheel)
        0x15, 0x81,       //     Logical Min -127
        0x25, 0x7F,       //     Logical Max 127
        0x75, 0x08,       //     Report Size 8
        0x95, 0x01,       //     Report Count 1
        0x81, 0x06,       //     Input (Data, Var, Rel)  wheel
        0x05, 0x0C,       //     Usage Page (Consumer)
        0x0A, 0x38, 0x02, //     Usage (AC Pan)
        0x15, 0x81,       //     Logical Min -127
        0x25, 0x7F,       //     Logical Max 127
        0x75, 0x08,       //     Report Size 8
        0x95, 0x01,       //     Report Count 1
        0x81, 0x06,       //     Input (Data, Var, Rel)  horizontal scroll
        0xC0,             //   End Collection
        0xC0,             // End Collection

        // ---- Consumer control (ID 3) ----
        0x05, 0x0C,       // Usage Page (Consumer)
        0x09, 0x01,       // Usage (Consumer Control)
        0xA1, 0x01,       // Collection (Application)
        0x85, 0x03,       //   Report ID 3
        0x15, 0x00,       //   Logical Min 0
        0x26, 0xFF, 0x03, //   Logical Max 1023
        0x19, 0x00,       //   Usage Min 0
        0x2A, 0xFF, 0x03, //   Usage Max 1023
        0x75, 0x10,       //   Report Size 16
        0x95, 0x01,       //   Report Count 1
        0x81, 0x00,       //   Input (Data, Array)
        0xC0,             // End Collection

        // ---- System control (ID 4) ----
        0x05, 0x01,       // Usage Page (Generic Desktop)
        0x09, 0x80,       // Usage (System Control)
        0xA1, 0x01,       // Collection (Application)
        0x85, 0x04,       //   Report ID 4
        0x09, 0x81,       //   Usage (System Power Down)
        0x09, 0x82,       //   Usage (System Sleep)
        0x09, 0x83,       //   Usage (System Wake Up)
        0x15, 0x00,       //   Logical Min 0
        0x25, 0x01,       //   Logical Max 1
        0x75, 0x01,       //   Report Size 1
        0x95, 0x03,       //   Report Count 3
        0x81, 0x02,       //   Input (Data, Var, Abs)
        0x95, 0x05,       //   Report Count 5
        0x81, 0x01,       //   Input (Const)  padding
        0xC0,             // End Collection

        // ---- Gamepad (ID 5) ----
        0x05, 0x01,       // Usage Page (Generic Desktop)
        0x09, 0x05,       // Usage (Gamepad)
        0xA1, 0x01,       // Collection (Application)
        0x85, 0x05,       //   Report ID 5
        0x05, 0x09,       //   Usage Page (Button)
        0x19, 0x01,       //   Usage Min 1
        0x29, 0x10,       //   Usage Max 16
        0x15, 0x00,       //   Logical Min 0
        0x25, 0x01,       //   Logical Max 1
        0x75, 0x01,       //   Report Size 1
        0x95, 0x10,       //   Report Count 16
        0x81, 0x02,       //   Input (Data, Var, Abs)  buttons
        0x05, 0x01,       //   Usage Page (Generic Desktop)
        0x09, 0x39,       //   Usage (Hat switch)
        0x15, 0x00,       //   Logical Min 0
        0x25, 0x07,       //   Logical Max 7
        0x35, 0x00,       //   Physical Min 0
        0x46, 0x3B, 0x01, //   Physical Max 315
        0x65, 0x14,       //   Unit (Degrees)
        0x75, 0x04,       //   Report Size 4
        0x95, 0x01,       //   Report Count 1
        0x81, 0x42,       //   Input (Data, Var, Abs, Null)  hat
        0x65, 0x00,       //   Unit (None)
        0x45, 0x00,       //   Physical Max 0
        0x75, 0x04,       //   Report Size 4
        0x95, 0x01,       //   Report Count 1
        0x81, 0x01,       //   Input (Const)  padding
        0x09, 0x30,       //   Usage (X)
        0x09, 0x31,       //   Usage (Y)
        0x09, 0x32,       //   Usage (Z)
        0x09, 0x35,       //   Usage (Rz)
        0x15, 0x81,       //   Logical Min -127
        0x25, 0x7F,       //   Logical Max 127
        0x75, 0x08,       //   Report Size 8
        0x95, 0x04,       //   Report Count 4
        0x81, 0x02,       //   Input (Data, Var, Abs)  sticks
        0x05, 0x02,       //   Usage Page (Simulation Controls)
        0x09, 0xC5,       //   Usage (Brake)
        0x09, 0xC4,       //   Usage (Accelerator)
        0x15, 0x00,       //   Logical Min 0
        0x26, 0xFF, 0x00, //   Logical Max 255
        0x75, 0x08,       //   Report Size 8
        0x95, 0x02,       //   Report Count 2
        0x81, 0x02,       //   Input (Data, Var, Abs)  triggers
        0xC0,             // End Collection
    )

    val bytes: ByteArray = ByteArray(ints.size) { ints[it].toByte() }
}
