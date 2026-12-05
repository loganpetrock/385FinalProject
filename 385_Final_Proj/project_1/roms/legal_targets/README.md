# Legal cartridge targets

These ROM images are intentionally limited to software whose authors permit
download and redistribution. They are test inputs for the FPGA compatibility
work; neither image is expected to run correctly on the current hardware yet.

## Libbet and the Magic Floor

- File: `libbet/libbet.gb`
- Source: <https://emulators.org/software/libbet/>
- Original source: <https://github.com/pinobatch/libbet>
- License: zlib; preserved in `libbet/LICENSE`
- SHA-256: `3607412031C8287CF878299CE96E581E85B852DDE703806343B95576FA3FF1A9`
- Header: 32 KiB, ROM-only mapper, no cartridge RAM, DMG/CGB compatible

This is the first playable compatibility target. It fits the existing loader
and does not require cartridge bank switching. Start with its DMG-compatible
rendering path, then enable its color-enhanced path as CGB support is added.

## cgb-acid2

- File: `cgb-acid2/cgb-acid2.gbc`
- Source: <https://github.com/mattcurrie/cgb-acid2>
- Release: <https://github.com/mattcurrie/cgb-acid2/releases/tag/v1.1>
- License: MIT; preserved in `cgb-acid2/LICENSE`
- SHA-256: `197FB0BCEC544F0400527FC707E0A94F55435974986E6986B424ACE5DE81720E`
- Header: 32 KiB, ROM-only mapper, no cartridge RAM, CGB required

This is a diagnostic rather than a game. Use it after basic cartridge startup,
interrupts, LCD control, sprites, window rendering, CGB palettes, VRAM bank 1,
tile attributes, and priority behavior exist. Its reference image makes PPU
failures visible and repeatable.

Inspect either image with:

```powershell
powershell -ExecutionPolicy Bypass `
  -File cpu_test\inspect_gb_rom.ps1 `
  -RomPath roms\legal_targets\libbet\libbet.gb
```
