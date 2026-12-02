# Lab 6 USB keyboard target

The Lab 6 MicroBlaze/MAX3421E USB keyboard design is registered inside
`project_1.xpr` as a second hardware target. It does not replace or modify the
existing `gb_hdmi_top` target.

Vivado objects:

- source set: `usb_sources`
- constraint set: `usb_constrs`
- synthesis run: `usb_synth_1`
- implementation run: `usb_impl_1`
- top module: `usb_input_top`
- MicroBlaze block design: `mb_block.bd`

The corresponding Vitis application sources are in `software/`. They are the
same completed sources used for the board test in which the MAX3421E reported
revision `0x19`, the Logitech keyboard enumerated, and the USB state reached
`USB_STATE_RUNNING`.

To build the USB hardware from the Vivado GUI, open `project_1.xpr`, select
`usb_impl_1` in Design Runs, and launch it through Generate Bitstream. The
normal final-project target remains `impl_1`.

For a command-line build, run `build_usb.tcl` with Vivado 2022.2. It builds
only `usb_synth_1` and `usb_impl_1`; it does not reset or rebuild `impl_1`.

After generating the USB bitstream, export/update the hardware platform in
Vitis and build the application using the files in `software/`. The software
prints USB status and keycodes over UART and writes the current keyboard report
to the GPIOs displayed on the two hexadecimal displays.

## Combined CPU/PPU/HDMI + USB target

The combined target keeps the standalone targets intact while placing the USB
keyboard, Game Boy CPU/PPU, framebuffer, scaler, and HDMI transmitter in one
FPGA configuration. The raw HID GPIO report passes through
`gb_keyboard_mapper` and drives the CPU memory wrapper's JOYP input.

- source set: `combined_sources`
- constraint set: `combined_constrs`
- synthesis run: `combined_synth_1`
- implementation run: `combined_impl_1`
- top module: `gb_usb_top`

Run `integrate_combined_sources.tcl` once to register it, then run
`build_combined.tcl`. The script synthesizes and implements the combined
hardware, then embeds the verified firmware from `firmware/mb_usb.elf` to
generate `project_1.runs/combined_impl_1/gb_usb_top_with_usb.bit`.

To test a newly compiled USB application instead of the bundled verified
firmware, pass its ELF as a Tcl argument:

```
vivado -mode batch -source build_combined.tcl -tclargs path/to/mb_usb.elf
```

This also creates `project_1.runs/combined_impl_1/gb_usb_top_with_usb.bit`.

From PowerShell at the repository root, the complete reproducible build is:

```
& C:\Xilinx\Vivado\2022.2\bin\vivado.bat `
  -mode batch `
  -source .\385_Final_Proj\project_1\usb_input\build_combined.tcl
```

Program `gb_usb_top_with_usb.bit`, not the base `gb_usb_top.bit`. The base
image contains only the MicroBlaze bootloop and therefore cannot read keys.

## Game Boy keyboard mapping

`gb_keyboard_mapper.sv` converts the two keyboard-report GPIO words into the
active-low Game Boy order `{Start, Select, B, A, Down, Up, Left, Right}`:

- W or Up Arrow: Up
- A or Left Arrow: Left
- D or Right Arrow: Right
- S or Down Arrow: Down
- C: Game Boy A
- V: Game Boy B
- Enter: Start
- Right Shift: Select

The firmware places keycodes 0..3 on GPIO channel 1. GPIO channel 2 contains
keycodes 4..5 and the modifier byte, which is required to distinguish right
Shift from left Shift. The bundled `firmware/mb_usb.elf` includes this updated
two-channel report format and can be embedded directly by `build_combined.tcl`.
