# Generate the Urbana-board native-UI MIG from the checked-in PRJ file.
# Run from Vivado 2022.2:
#   vivado -mode batch -source generate_urbana_mig.tcl

set script_dir [file dirname [file normalize [info script]]]
set project_dir [file normalize [file join $script_dir ..]]
set ip_root [file join $project_dir project_1.srcs sources_1 ip]
set ip_dir [file join $ip_root mig_7series_0]
set prj_file [file join $script_dir urbana_gb_mig.prj]
file mkdir $ip_root

create_project -in_memory -part xc7s50csga324-2
set_property target_language Verilog [current_project]
create_ip -name mig_7series -vendor xilinx.com -library ip \
    -module_name mig_7series_0 -dir $ip_root -force
set_property CONFIG.XML_INPUT_FILE $prj_file [get_ips mig_7series_0]
generate_target all [get_ips mig_7series_0]
source [file join $script_dir apply_urbana_mig_workaround.tcl]
apply_urbana_mig_workaround [file join $ip_dir mig_7series_0 user_design rtl \
                                 mig_7series_0_mig.v]
export_ip_user_files -of_objects [get_ips mig_7series_0] \
    -no_script -sync -force -quiet

puts "URBANA_MIG_XCI=[get_property IP_FILE [get_ips mig_7series_0]]"
puts "URBANA_MIG_GENERATION_PASS"
