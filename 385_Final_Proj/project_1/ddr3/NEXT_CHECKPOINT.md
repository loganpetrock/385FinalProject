# Next playable-game checkpoint

## Current state

The complete USB keyboard, HDMI, CPU/PPU, and DDR3 target now contains the
203-byte Target Chase ROM installed from the PC. Automated verification passes:

- the CPU initializes red-player and green-target tiles plus the 18-row map;
- WASD/arrow input moves the player one tile per press;
- reaching the target relocates it;
- the PPU renders the expected red and green pixels;
- all 203 ROM bytes load into DDR3 and read back through the cached CPU path;
- the routed design meets timing with setup WNS `+0.655 ns`, hold slack
  `+0.053 ns`, and zero DRC errors; and
- the USB-firmware-inserted bitstream programs successfully.

## Hardware acceptance

Board acceptance passed on 2026-12-05. After reprogramming the combined target,
the user confirmed that the HDMI display and Target Chase image/game were
working on the connected monitor.

## PC ROM workflow

`cpu_test/install_ddr_rom.ps1` embeds a flat binary of 1 to 32768 bytes into
the tracked Test_ROM COE and synthesizable DDR preload source. Rebuild and
reprogram after installing a different ROM. This is intentionally a build-time
workflow, not a live serial transfer.

## Next work: Game Boy Color ROM compatibility

Use PC-installed ROM images and keep SD-card work out of this branch. Cartridge
header inspection and explicit compatibility reporting are now available. Next,
select a small legal CGB test or homebrew ROM and implement its missing
dependencies in measured steps: correct CPU timing and interrupts, cartridge
banking, CGB memory/register banking, LCD timing/registers, palettes, sprites,
and DMA. Arbitrary commercial Game Boy Color ROMs are not yet expected to run.

Inspect a candidate image before trying to install it:

```powershell
powershell -ExecutionPolicy Bypass `
  -File cpu_test\inspect_gb_rom.ps1 `
  -RomPath C:\path\to\candidate.gbc
```

The report identifies the CGB flag, mapper, declared ROM/RAM sizes, logo and
header-checksum validity, current loader capacity, and unimplemented hardware
dependencies. Use legal homebrew/test ROMs or a cartridge dump you are allowed
to use.

Two licensed targets are checked into `roms/legal_targets`:

1. `libbet.gb` is the first playable goal. It is a valid 32 KiB ROM-only game
   with no cartridge RAM and supports both DMG and CGB hardware.
2. `cgb-acid2.gbc` is the later CGB PPU correctness test. It is also a valid
   32 KiB ROM-only image, so failures will describe CPU/PPU/I/O compatibility
   rather than missing mapper hardware.
