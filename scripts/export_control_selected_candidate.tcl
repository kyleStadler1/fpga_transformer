# Promote an explicitly selected, completed implementation run after the
# caller has approved its timing result. This does not package or deploy it.
# Usage: vivado -mode batch -source scripts/export_control_selected_candidate.tcl \
#          -tclargs allowed_negative_setup_ns selected_run_name
if {$argc != 2} { error "Usage: -tclargs allowed_negative_setup_ns selected_run_name" }
set root [file normalize [file join [file dirname [info script]] ..]]
source [file join $root boards kv260 board_config.tcl]
set allowance [lindex $argv 0]
set selected_name [lindex $argv 1]
set period [expr {1000000000.0/$BITNET_PL_CLOCK_HZ}]
if {![string is double -strict $allowance] || !($allowance >= 0 && $allowance <= 0.05*$period)} {
    error "Setup allowance must be finite and between zero and 5% of the period"
}
if {![regexp {^[[:alnum:]_]+$} $selected_name]} {
    error "Selected implementation run name must contain only letters, digits, and underscores"
}

set output [file join $root build control]
set project_root [file join $output project bitnet_control]
set project_file [file join $output project bitnet_control.xpr]
set validation_dir [file join $output selected-candidate-validation]
if {[file exists $validation_dir]} {
    error "Validation directory already exists; inspect it before retrying: $validation_dir"
}

# Verify the frozen source set before reading or exporting any run artifacts.
exec env -u PYTHONHOME -u LD_LIBRARY_PATH [file join $root .venv bin python] \
    [file join $root tools control_build.py] inputs
set_param general.maxThreads 2
open_project $project_file
set selected [get_runs -quiet $selected_name]
if {[llength $selected] != 1} { error "Implementation run not found: $selected_name" }
if {[get_property PROGRESS $selected] ne "100%"} {
    error "Selected implementation run is incomplete: $selected_name"
}
set run_dir [file join $project_root.runs $selected_name]
set selected_bit [file join $run_dir system_wrapper.bit]
if {![file isfile $selected_bit]} { error "Selected run has no completed bitstream: $selected_bit" }

open_run $selected
if {[get_property PERIOD [get_clocks clk_pl_0]] != 10.0} {
    error "Selected run has the wrong 100 MHz PS input clock constraint"
}
set control_clock_pin [get_pins -hier -filter {NAME =~ */control/inst/clk}]
if {[llength $control_clock_pin] != 1} { error "Missing or ambiguous control clock sink" }
set control_clock [get_clocks -of_objects $control_clock_pin]
if {[llength $control_clock] != 1 || abs([get_property PERIOD $control_clock]-$period)>0.000501} {
    error "Selected run's generated control clock differs from board configuration"
}

# Generate candidate reports away from canonical outputs. Promote them only
# after the same pulse-width, unconstrained-endpoint, hold, and setup checks
# used by the firmware packager have accepted the selected result.
file mkdir $validation_dir
set candidate_timing [file join $validation_dir timing.rpt]
set candidate_utilization [file join $validation_dir utilization.rpt]
set candidate_clock [file join $validation_dir clock.json]
report_timing_summary -report_unconstrained -file $candidate_timing
report_utilization -file $candidate_utilization
set setup_slack [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
set hold_slack [get_property SLACK [get_timing_paths -max_paths 1 -hold]]
if {$setup_slack < -$allowance || $hold_slack < 0} {
    error "Selected candidate exceeds allowance or hold margin: setup=$setup_slack hold=$hold_slack allowed=$allowance"
}
set clock_channel [open $candidate_clock w]
puts $clock_channel [format {{"nominal_hz":%d,"input_period_ns":10.0,"output_period_ns":%.6f,"output_clock":"%s"}} \
    $BITNET_PL_CLOCK_HZ [get_property PERIOD $control_clock] [get_property NAME $control_clock]]
close $clock_channel

set validator {
import json, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
from tools.control_clock import validate_clock
from tools.package_control import validate_timing
timing_path, clock_path = map(Path, sys.argv[2:4])
nominal_hz = int(sys.argv[4])
allowance = float(sys.argv[5])
clock = json.loads(clock_path.read_text())
validated_clock = validate_clock(clock, nominal_hz)
metrics = validate_timing(timing_path.read_text(), validated_clock["output_period_ns"], allowance)
print(f"PASS: selected timing checks {metrics}")
}
exec env -u PYTHONHOME -u LD_LIBRARY_PATH [file join $root .venv bin python] \
    -c $validator $root $candidate_timing $candidate_clock $BITNET_PL_CLOCK_HZ $allowance

# Only after validation, replace canonical evidence with the selected run and
# create the matching XSA and build receipt. Packaging/deployment remains a
# separate step.
file copy -force $candidate_timing [file join $output timing.rpt]
file copy -force $candidate_utilization [file join $output utilization.rpt]
file copy -force $candidate_clock [file join $output clock.json]
file copy -force $selected_bit [file join $output bitnet-control.bit]
write_hw_platform -fixed -include_bit -force -file [file join $output bitnet-control.xsa]
exec env -u PYTHONHOME -u LD_LIBRARY_PATH [file join $root .venv bin python] \
    [file join $root tools control_build.py] finish
puts "SELECTED RUN EXPORTED: $selected_name setup=$setup_slack hold=$hold_slack allowance=$allowance; firmware packaging and board validation remain separate"
close_project
exit
