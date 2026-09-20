# Separate DDR-only diagnostic firmware; no transformer deployment.
if {$argc!=1 || [lindex $argv 0] ni {synth implement}} {error "Usage: -tclargs synth|implement"}
set phase [lindex $argv 0]
set root [file normalize [file join [file dirname [info script]] ..]]
set output [file join $root build read-probe]
set_param general.maxThreads 2
if {$phase eq "synth"} {
    exec env -u PYTHONHOME -u LD_LIBRARY_PATH [file join $root .venv bin python] [file join $root tools read_probe_build.py] begin
    source [file join $root scripts create_read_probe_project.tcl]
    create_ip_run [get_files system.bd]
    foreach run [get_runs -filter {IS_SYNTHESIS == 1}] {
        set_property STEPS.SYNTH_DESIGN.TCL.PRE [file join $root scripts synth_limits.tcl] $run
    }
    launch_runs synth_1 -jobs 1
    wait_on_run synth_1
    if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "Probe synthesis failed"}
    puts "PASS: probe synthesis; physical timing and packaging remain pending"
} else {
    exec env -u PYTHONHOME -u LD_LIBRARY_PATH [file join $root .venv bin python] [file join $root tools read_probe_build.py] inputs
    open_project [file join $output project read_probe.xpr]
    if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {error "Probe synthesis incomplete"}
    if {[get_property STATUS [get_runs impl_1]] ne "Not started"} {error "Probe implementation already started; inspect its worker"}
    launch_runs impl_1 -to_step write_bitstream -jobs 1
    wait_on_run impl_1
    if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {error "Probe implementation failed"}
    open_run impl_1
    report_utilization -file [file join $output utilization.rpt]
    report_timing_summary -file [file join $output timing.rpt]
    set paths [get_timing_paths -max_paths 1 -setup]
    set holds [get_timing_paths -max_paths 1 -hold]
    if {[llength $paths]!=1 || [llength $holds]!=1} {error "Missing timing paths"}
    set wns [get_property SLACK $paths]
    set whs [get_property SLACK $holds]
    if {$wns<0 || $whs<0} {error "Probe timing failed WNS=$wns WHS=$whs"}
    set pin [get_pins -hier -filter {NAME =~ */control/inst/clk}]
    if {[llength $pin]!=1} {error "Missing probe clock pin"}
    set clocks [get_clocks -of_objects $pin]
    if {[llength $clocks]!=1 || abs([get_property PERIOD $clocks]-10.0)>0.000501} {error "Wrong probe clock"}
    file copy -force [file join $output project read_probe.runs impl_1 system_wrapper.bit] [file join $output read-probe.bit]
    write_hw_platform -fixed -include_bit -force -file [file join $output read-probe.xsa]
    set record [open [file join $output result.json] w]
    puts $record [format {{"passed":true,"clock_mhz":100,"setup_slack_ns":%s,"hold_slack_ns":%s,"scope":"Physical probe build; source receipt, board packaging and measurements still required"}} $wns $whs]
    close $record
    exec env -u PYTHONHOME -u LD_LIBRARY_PATH [file join $root .venv bin python] [file join $root tools read_probe_build.py] finish
    puts "PASS: probe physical timing WNS=$wns WHS=$whs"
}
close_project
