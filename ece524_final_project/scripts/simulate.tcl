# vivado -mode batch -source scripts/simulate.tcl -tclargs video
# Use i2c instead of video to test the control bus.
set root [file normalize [file join [file dirname [info script]] ..]]
set test video
if {$argc > 0} {set test [lindex $argv 0]}
if {$test ni {video i2c}} {error "Test must be video or i2c"}
create_project -force sim_$test [file join $root build sim_$test] -part xc7z020clg484-1
add_files [list [file join $root rtl video_core.v] [file join $root rtl adv7511_config.v]]
add_files -fileset sim_1 [file join $root sim tb_$test.sv]
set_property top tb_$test [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
launch_simulation
close_sim
close_project
