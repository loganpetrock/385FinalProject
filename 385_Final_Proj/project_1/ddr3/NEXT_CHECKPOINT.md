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

## Immediate hardware acceptance

On the connected board, confirm:

1. LED0, LED1, and LED3 are on; LED2 and LED4 are off after startup.
2. HDMI shows a red player near the center and a green target upper-left.
3. W/A/S/D and the arrow keys move the player exactly one tile per press.
4. Moving left five times and up four times reaches the first target and moves
   it to the lower-right.
5. BTN0 clears the display briefly, recalibrates DDR3, and restarts the game.

Do not merge the playable-ROM branch until those observations pass.

## PC ROM workflow

`cpu_test/install_ddr_rom.ps1` embeds a flat binary of 1 to 32768 bytes into
the tracked Test_ROM COE and synthesizable DDR preload source. Rebuild and
reprogram after installing a different ROM. This is intentionally a build-time
workflow, not a live serial transfer.

## Work after acceptance

Continue by improving the playable software first: scoring, more targets,
walls, or additional tile art can all use the current hardware. If a chosen ROM
needs functionality that is not present, add only that required hardware next.
Likely future items are timer/interrupt behavior, more LCD registers, OAM and
sprites, and cartridge banking. Arbitrary commercial Game Boy ROMs are not yet
expected to run.
