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

## Combined HDMI + USB target

The combined target keeps the standalone targets intact while placing both
subsystems in one FPGA configuration:

- source set: `combined_sources`
- constraint set: `combined_constrs`
- synthesis run: `combined_synth_1`
- implementation run: `combined_impl_1`
- top module: `gb_usb_top`

Run `integrate_combined_sources.tcl` once to register it, then run
`build_combined.tcl` to generate
`project_1.runs/combined_impl_1/gb_usb_top.bit`.

To embed the compiled USB application so both HDMI and USB start from one
programming operation, pass the ELF as a Tcl argument:

```
vivado -mode batch -source build_combined.tcl -tclargs path/to/mb_usb.elf
```

This creates `project_1.runs/combined_impl_1/gb_usb_top_with_usb.bit`.
