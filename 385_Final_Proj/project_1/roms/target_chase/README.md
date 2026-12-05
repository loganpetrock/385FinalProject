# Target Chase

Target Chase is a 203-byte flat ROM built for the currently implemented Game
Boy-compatible CPU, tile PPU, JOYP register, and DDR3 cartridge path.

- Red square: player.
- Green square: target.
- Move with W/A/S/D or the arrow keys.
- Movement is limited to the visible 20-by-18 tile area.
- Reaching the target moves it between two positions.
- BTN0 restarts the hardware and game.

Build the ROM and install it into the project from `project_1`:

```powershell
powershell -ExecutionPolicy Bypass `
  -File roms\target_chase\build_target_chase_rom.ps1

powershell -ExecutionPolicy Bypass `
  -File cpu_test\install_ddr_rom.ps1 `
  -RomPath roms\target_chase\target_chase.gb
```

Then verify and build:

```text
cpu_test\run_cpu_ppu_integration_test.bat
cpu_test\run_ddr3_checkpoint_rom_test.bat
cpu_test\build_combined_ddr3_bitstream.bat
cpu_test\program_combined_ddr3.bat
```

The installer is a build-time PC workflow: it embeds the selected flat binary
into the FPGA bitstream's DDR preload source. It is not a live UART transfer.
Changing the ROM therefore requires rebuilding and reprogramming the bitstream.

Board acceptance passed on 2026-12-05: after reprogramming the combined target,
the HDMI display and Target Chase output were confirmed working on the monitor.

The loader accepts binaries up to 32 KiB, but that does not mean arbitrary
commercial Game Boy ROMs are currently supported. A compatible ROM must start
at address `0x0000` and use only the CPU, memory, JOYP, and tile-rendering
behavior implemented by this project.

Current ROM SHA-256:

```text
0D64C2FD9FB6AA40E730B8E4A2CFF9C1D6FD852DDB797CF2FDBE3E2EEC2FD2E1
```
