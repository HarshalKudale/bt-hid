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
 *  6 touchpad 34 bytes  5 contacts (flags, id, x16, y16), scan time, contact count, button
 *
 * Feature reports for the touchpad (Windows Precision Touchpad layout, also what
 * Linux hid-multitouch, Android and ChromeOS expect):
 *  7 device capabilities  2 bytes   contact count maximum, pad type
 *  8 certification blob 256 bytes   Microsoft's default blob
 *  9 input mode           1 byte    host writes 3 to switch to multi-touch
 * 10 selective reporting  1 byte    surface switch, button switch
 */
object HidDescriptor {
    const val VERSION = 2

    const val ID_KEYBOARD = 1
    const val ID_MOUSE = 2
    const val ID_CONSUMER = 3
    const val ID_SYSTEM = 4
    const val ID_GAMEPAD = 5
    const val ID_TOUCHPAD = 6
    const val ID_TP_CAPS = 7
    const val ID_TP_CERT = 8
    const val ID_TP_INPUT_MODE = 9
    const val ID_TP_REPORTING = 10

    const val TP_MAX_CONTACTS = 5
    /** Touch surface: 100 mm x 100 mm, 30 logical units per mm (about 760 dpi). */
    const val TP_LOGICAL_MAX = 3000
    const val TP_PHYSICAL_MAX = 1000 // in 0.1 mm (unit cm, exponent -2)
    const val INPUT_MODE_TOUCHPAD = 3

    val reportSizes = mapOf(
        ID_KEYBOARD to 8,
        ID_MOUSE to 7,
        ID_CONSUMER to 2,
        ID_SYSTEM to 1,
        ID_GAMEPAD to 9,
        ID_TOUCHPAD to 34,
    )

    val featureSizes = mapOf(
        ID_TP_CAPS to 2,
        ID_TP_CERT to 256,
        ID_TP_INPUT_MODE to 1,
        ID_TP_REPORTING to 1,
    )

    /** Contact Count Maximum = 5, Pad Type = 0 (clickpad: the app's click buttons). */
    val touchpadCaps = byteArrayOf(TP_MAX_CONTACTS.toByte(), 0)

    /**
     * Default "device certification status" blob that Windows reads before it
     * treats a device as a Precision Touchpad. Same bytes as Microsoft publishes and
     * as ChromeOS EC uses (common/i2c_hid_touchpad.c, BSD licence).
     */
    val certificationBlob: ByteArray = intArrayOf(
        0xFC, 0x28, 0xFE, 0x84, 0x40, 0xCB, 0x9A, 0x87, 0x0D, 0xBE, 0x57, 0x3C,
        0xB6, 0x70, 0x09, 0x88, 0x07, 0x97, 0x2D, 0x2B, 0xE3, 0x38, 0x34, 0xB6,
        0x6C, 0xED, 0xB0, 0xF7, 0xE5, 0x9C, 0xF6, 0xC2, 0x2E, 0x84, 0x1B, 0xE8,
        0xB4, 0x51, 0x78, 0x43, 0x1F, 0x28, 0x4B, 0x7C, 0x2D, 0x53, 0xAF, 0xFC,
        0x47, 0x70, 0x1B, 0x59, 0x6F, 0x74, 0x43, 0xC4, 0xF3, 0x47, 0x18, 0x53,
        0x1A, 0xA2, 0xA1, 0x71, 0xC7, 0x95, 0x0E, 0x31, 0x55, 0x21, 0xD3, 0xB5,
        0x1E, 0xE9, 0x0C, 0xBA, 0xEC, 0xB8, 0x89, 0x19, 0x3E, 0xB3, 0xAF, 0x75,
        0x81, 0x9D, 0x53, 0xB9, 0x41, 0x57, 0xF4, 0x6D, 0x39, 0x25, 0x29, 0x7C,
        0x87, 0xD9, 0xB4, 0x98, 0x45, 0x7D, 0xA7, 0x26, 0x9C, 0x65, 0x3B, 0x85,
        0x68, 0x89, 0xD7, 0x3B, 0xBD, 0xFF, 0x14, 0x67, 0xF2, 0x2B, 0xF0, 0x2A,
        0x41, 0x54, 0xF0, 0xFD, 0x2C, 0x66, 0x7C, 0xF8, 0xC0, 0x8F, 0x33, 0x13,
        0x03, 0xF1, 0xD3, 0xC1, 0x0B, 0x89, 0xD9, 0x1B, 0x62, 0xCD, 0x51, 0xB7,
        0x80, 0xB8, 0xAF, 0x3A, 0x10, 0xC1, 0x8A, 0x5B, 0xE8, 0x8A, 0x56, 0xF0,
        0x8C, 0xAA, 0xFA, 0x35, 0xE9, 0x42, 0xC4, 0xD8, 0x55, 0xC3, 0x38, 0xCC,
        0x2B, 0x53, 0x5C, 0x69, 0x52, 0xD5, 0xC8, 0x73, 0x02, 0x38, 0x7C, 0x73,
        0xB6, 0x41, 0xE7, 0xFF, 0x05, 0xD8, 0x2B, 0x79, 0x9A, 0xE2, 0x34, 0x60,
        0x8F, 0xA3, 0x32, 0x1F, 0x09, 0x78, 0x62, 0xBC, 0x80, 0xE3, 0x0F, 0xBD,
        0x65, 0x20, 0x08, 0x13, 0xC1, 0xE2, 0xEE, 0x53, 0x2D, 0x86, 0x7E, 0xA7,
        0x5A, 0xC5, 0xD3, 0x7D, 0x98, 0xBE, 0x31, 0x48, 0x1F, 0xFB, 0xDA, 0xAF,
        0xA2, 0xA8, 0x6A, 0x89, 0xD6, 0xBF, 0xF2, 0xD3, 0x32, 0x2A, 0x9A, 0xE4,
        0xCF, 0x17, 0xB7, 0xB8, 0xF4, 0xE1, 0x33, 0x08, 0x24, 0x8B, 0xC4, 0x43,
        0xA5, 0xE5, 0x24, 0xC2,
    ).let { a -> ByteArray(a.size) { a[it].toByte() } }

    private fun finger(): IntArray = intArrayOf(
        0x05, 0x0D,       //   Usage Page (Digitizer)
        0x09, 0x22,       //   Usage (Finger)
        0xA1, 0x02,       //   Collection (Logical)
        0x09, 0x47,       //     Usage (Confidence)
        0x09, 0x42,       //     Usage (Tip Switch)
        0x15, 0x00,       //     Logical Min 0
        0x25, 0x01,       //     Logical Max 1
        0x75, 0x01,       //     Report Size 1
        0x95, 0x02,       //     Report Count 2
        0x81, 0x02,       //     Input (Data, Var, Abs)
        0x95, 0x06,       //     Report Count 6
        0x81, 0x03,       //     Input (Const)  padding
        0x09, 0x51,       //     Usage (Contact Identifier)
        0x25, 0x0F,       //     Logical Max 15
        0x75, 0x08,       //     Report Size 8
        0x95, 0x01,       //     Report Count 1
        0x81, 0x02,       //     Input (Data, Var, Abs)
        0x05, 0x01,       //     Usage Page (Generic Desktop)
        0x09, 0x30,       //     Usage (X)
        0x55, 0x0E,       //     Unit Exponent (-2)
        0x65, 0x11,       //     Unit (cm)
        0x35, 0x00,       //     Physical Min 0
        0x46, TP_PHYSICAL_MAX and 0xFF, TP_PHYSICAL_MAX shr 8, // Physical Max
        0x26, TP_LOGICAL_MAX and 0xFF, TP_LOGICAL_MAX shr 8,   // Logical Max
        0x75, 0x10,       //     Report Size 16
        0x95, 0x01,       //     Report Count 1
        0x81, 0x02,       //     Input (Data, Var, Abs)
        0x09, 0x31,       //     Usage (Y)
        0x81, 0x02,       //     Input (Data, Var, Abs)
        0xC0,             //   End Collection
    )

    private val touchpad: IntArray = intArrayOf(
        // ---- Touchpad (ID 6), Windows Precision Touchpad layout ----
        0x05, 0x0D,       // Usage Page (Digitizer)
        0x09, 0x05,       // Usage (Touch Pad)
        0xA1, 0x01,       // Collection (Application)
        0x85, ID_TOUCHPAD,
    ) + finger() + finger() + finger() + finger() + finger() + intArrayOf(
        0x05, 0x0D,       //   Usage Page (Digitizer)
        0x55, 0x0C,       //   Unit Exponent (-4)
        0x66, 0x01, 0x10, //   Unit (seconds)
        0x47, 0xFF, 0xFF, 0x00, 0x00, // Physical Max 65535
        0x27, 0xFF, 0xFF, 0x00, 0x00, // Logical Max 65535
        0x75, 0x10,       //   Report Size 16
        0x95, 0x01,       //   Report Count 1
        0x09, 0x56,       //   Usage (Scan Time)
        0x81, 0x02,       //   Input (Data, Var, Abs)
        0x65, 0x00,       //   Unit (none)
        0x55, 0x00,       //   Unit Exponent 0
        0x35, 0x00,       //   Physical Min 0
        0x45, 0x00,       //   Physical Max 0
        0x09, 0x54,       //   Usage (Contact Count)
        0x25, 0x7F,       //   Logical Max 127
        0x75, 0x08,       //   Report Size 8
        0x95, 0x01,       //   Report Count 1
        0x81, 0x02,       //   Input (Data, Var, Abs)
        0x05, 0x09,       //   Usage Page (Button)
        0x09, 0x01,       //   Usage (Button 1)
        0x25, 0x01,       //   Logical Max 1
        0x75, 0x01,       //   Report Size 1
        0x95, 0x01,       //   Report Count 1
        0x81, 0x02,       //   Input (Data, Var, Abs)
        0x95, 0x07,       //   Report Count 7
        0x81, 0x03,       //   Input (Const)  padding
        // Device capabilities (feature 7)
        0x05, 0x0D,       //   Usage Page (Digitizer)
        0x85, ID_TP_CAPS,
        0x09, 0x55,       //   Usage (Contact Count Maximum)
        0x09, 0x59,       //   Usage (Pad Type)
        0x25, 0x0F,       //   Logical Max 15
        0x75, 0x08,       //   Report Size 8
        0x95, 0x02,       //   Report Count 2
        0xB1, 0x02,       //   Feature (Data, Var, Abs)
        // Certification status (feature 8)
        0x06, 0x00, 0xFF, //   Usage Page (Vendor 0xFF00)
        0x85, ID_TP_CERT,
        0x09, 0xC5,       //   Usage (0xC5)
        0x15, 0x00,       //   Logical Min 0
        0x26, 0xFF, 0x00, //   Logical Max 255
        0x75, 0x08,       //   Report Size 8
        0x96, 0x00, 0x01, //   Report Count 256
        0xB1, 0x02,       //   Feature (Data, Var, Abs)
        0xC0,             // End Collection

        // ---- Touchpad configuration ----
        0x05, 0x0D,       // Usage Page (Digitizer)
        0x09, 0x0E,       // Usage (Configuration)
        0xA1, 0x01,       // Collection (Application)
        0x85, ID_TP_INPUT_MODE,
        0x09, 0x22,       //   Usage (Finger)
        0xA1, 0x02,       //   Collection (Logical)
        0x09, 0x52,       //     Usage (Input Mode)
        0x15, 0x00,       //     Logical Min 0
        0x25, 0x0A,       //     Logical Max 10
        0x75, 0x08,       //     Report Size 8
        0x95, 0x01,       //     Report Count 1
        0xB1, 0x02,       //     Feature (Data, Var, Abs)
        0xC0,             //   End Collection
        0x09, 0x22,       //   Usage (Finger)
        0xA1, 0x00,       //   Collection (Physical)
        0x85, ID_TP_REPORTING,
        0x09, 0x57,       //     Usage (Surface Switch)
        0x09, 0x58,       //     Usage (Button Switch)
        0x75, 0x01,       //     Report Size 1
        0x95, 0x02,       //     Report Count 2
        0x25, 0x01,       //     Logical Max 1
        0xB1, 0x02,       //     Feature (Data, Var, Abs)
        0x95, 0x06,       //     Report Count 6
        0xB1, 0x03,       //     Feature (Const)  padding
        0xC0,             //   End Collection
        0xC0,             // End Collection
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

    private val all: IntArray = ints + touchpad

    val bytes: ByteArray = ByteArray(all.size) { all[it].toByte() }
}
