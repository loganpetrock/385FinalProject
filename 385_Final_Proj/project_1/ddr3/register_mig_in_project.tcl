# Register the generated MIG XCI with the existing Vivado project. Safe to run
# repeatedly; it only adds the IP when it is not already present.

set script_dir [file dirname [file normalize [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
set xpr_file [file join $project_dir project_1.xpr]
set xci_file [file join $project_dir project_1.srcs sources_1 ip \
                  mig_7series_0 mig_7series_0.xci]
set ref_xci_file [file join $project_dir project_1.srcs sources_1 ip \
                      ddr_ref_clk_wiz ddr_ref_clk_wiz.xci]

open_project $xpr_file
if {[llength [get_files -quiet $xci_file]] == 0} {
    add_files -norecurse $xci_file
}
if {[llength [get_files -quiet $ref_xci_file]] == 0} {
    add_files -norecurse $ref_xci_file
}
generate_target all [get_files [list $xci_file $ref_xci_file]]
update_compile_order -fileset sources_1
close_project
puts "URBANA_MIG_PROJECT_REGISTRATION_PASS"
