# Vivado 2022.2 emits an all-zero CS_MAP when the controller CS pin is disabled.
# On the Urbana board CS# is tied low, so no FPGA CS pin exists.  The all-zero
# map nevertheless aliases the two internal CS phases onto a used PHY slot and
# produces MDRV-1 during implementation.  Slot 12'h002 is unused by the fixed
# Urbana address/control map, so use it for this otherwise-unconnected signal.
proc apply_urbana_mig_workaround {mig_rtl} {
    set old_map "parameter CS_MAP     = 120'h000_000_000_000_000_000_000_000_000_000,"
    set new_map "parameter CS_MAP     = 120'h000_000_000_000_000_000_000_000_000_002,"
    set old_lanes "parameter PHY_0_BITLANES        = 48'h3FF_3FE_FFF_B7B,"
    set new_lanes "parameter PHY_0_BITLANES        = 48'h3FE_3FE_FFF_B7B,"

    set handle [open $mig_rtl r]
    set contents [read $handle]
    close $handle

    if {[string first $new_map $contents] >= 0 &&
        [string first $new_lanes $contents] >= 0} {
        puts "URBANA_MIG_CS_MAP_WORKAROUND_ALREADY_APPLIED"
        return
    }
    if {[string first $old_map $contents] < 0 &&
        [string first $new_map $contents] < 0} {
        error "Expected generated MIG CS_MAP was not found in $mig_rtl"
    }
    if {[string first $old_lanes $contents] < 0 &&
        [string first $new_lanes $contents] < 0} {
        error "Expected generated MIG PHY_0_BITLANES was not found in $mig_rtl"
    }

    set contents [string map [list $old_map $new_map \
                                   $old_lanes $new_lanes] $contents]
    set handle [open $mig_rtl w]
    puts -nonewline $handle $contents
    close $handle
    puts "URBANA_MIG_CS_MAP_WORKAROUND_APPLIED"
}
