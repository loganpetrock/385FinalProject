# Verified USB firmware

`mb_usb.elf` is the verified MicroBlaze application built from the sources in
`../software/`. It initializes the MAX3421E USB host controller, polls a USB
keyboard, prints reports over UART, and writes HID keycodes to the GPIOs that
drive the eight hexadecimal displays and `gb_keyboard_mapper`. GPIO channel 1
contains keycodes 0..3; GPIO channel 2 contains keycodes 4..5 and the HID
modifier byte used for right Shift/Select.

The ELF is intentionally versioned so a fresh checkout can reproduce the
complete HDMI + live-keyboard bitstream using Vivado alone. Developers can
still rebuild the application in Vitis and pass a replacement ELF to
`../build_combined.tcl` with `-tclargs`.

Verified SHA-256:

```
345C29DFBFFEB47CA0F7B37840F262AEF94417F98AC9A95BA6709789211CA37E
```
