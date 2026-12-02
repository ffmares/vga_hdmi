# Vivado 2023.2: vivado -mode batch -source scripts/build.tcl
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root build]
file mkdir $out
create_project -force zed_video [file join $out vivado] -part xc7z020clg484-1
add_files [glob [file join $root rtl *.v]]
add_files [file join $root ece524_final_project.srcs sources_1 new main.v]
add_files -fileset constrs_1 [file join $root ece524_final_project.srcs constrs_1 new vga_test.xdc]
set_property top main [get_filesets sources_1]
add_files -fileset sim_1 [glob [file join $root sim *.sv]]
set_property top tb_video [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
synth_design -top main -part xc7z020clg484-1
report_utilization -file [file join $out utilization_synth.rpt]
opt_design
place_design
phys_opt_design
route_design
report_utilization -file [file join $out utilization_route.rpt]
report_timing_summary -delay_type min_max -report_unconstrained -file [file join $out timing.rpt]
report_clock_interaction -file [file join $out clocks.rpt]
report_cdc -file [file join $out cdc.rpt]
report_drc -file [file join $out drc.rpt]
write_checkpoint -force [file join $out routed.dcp]
foreach delay_type {max min} {
    set paths [get_timing_paths -delay_type $delay_type -max_paths 1]
    if {[llength $paths] == 0} { error "No $delay_type timing paths found" }
    if {[get_property SLACK [lindex $paths 0]] < 0} {
        error "Timing failed ($delay_type). See build/timing.rpt; no bitstream written."
    }
}
write_bitstream -force [file join $out main.bit]
puts "Build complete: $out/main.bit. Review timing, CDC, and DRC reports before board testing."
