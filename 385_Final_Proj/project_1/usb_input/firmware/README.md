# Verified USB firmware

`mb_usb.elf` is the verified MicroBlaze application built from the sources in
`../software/`. It initializes the MAX3421E USB host controller, polls a USB
keyboard, prints reports over UART, and writes HID keycodes to the GPIOs that
drive the eight hexadecimal displays.

The ELF is intentionally versioned so a fresh checkout can reproduce the
complete HDMI + live-keyboard bitstream using Vivado alone. Developers can
still rebuild the application in Vitis and pass a replacement ELF to
`../build_combined.tcl` with `-tclargs`.

Verified SHA-256:

```
2AC4EC041E01CA6464EE72A8D21D0AFCFDDC4B8218193FC61AD782721B85BFAC
```
