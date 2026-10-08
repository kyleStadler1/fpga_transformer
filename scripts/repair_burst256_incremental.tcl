# Run a bounded incremental implementation trial without touching impl_1 or
# the canonical build/control exports. Invoke from the repository root with:
#   vivado -mode batch -source scripts/repair_burst256_incremental.tcl

if {$argc != 0} { error "Usage: no -tclargs accepted" }
set root [file normalize [file join [file dirname [info script]] ..]]
set control [file join $root build control]
set project_file [file join $control project bitnet_control.xpr]
set project_root [file join $control project bitnet_control]
set repair_output [file join $control incremental-repair]
set run_name impl_rc7_incremental
set reference_dcp [file normalize [file join $root .. rc6-245-worktree build control project bitnet_control.runs impl_1 system_wrapper_postroute_physopt.dcp]]
set expected_inputs_hash 903a83db6a12b6efe45bda8fa59fb87b27a8213320f69b42aef7c83c6488ecb1
set expected_reference_hash d0a8fa18c7fcecc8ddcd8752429ed47d90d4271c0d9f66106424daac954bd765
set expected_parent_hash 867a646b553874209a06e96f778478f0171d1b3b0d7370c42e6673424bbdb985
set expected_synth_parent_hash b8f1d411ead9a599f83d4b15ed68835708e8c265d41db4eea5e5ebc73e2f73fb

proc sha256_file {path} {
    if {![file isfile $path]} { error "Missing required file: $path" }
    return [lindex [exec sha256sum $path] 0]
}

proc json_quote {value} {
    set escaped [string map [list "\\" "\\\\" "\"" "\\\"" "\n" "\\n" "\r" "\\r" "\t" "\\t"] $value]
    return "\"$escaped\""
}

if {![file isfile $project_file]} { error "Missing Vivado project: $project_file" }
if {[file exists $repair_output]} { error "Repair output already exists; refusing to overwrite: $repair_output" }

# Verify every frozen RTL/project input against the receipt produced by the
# completed RC7 build before Vivado opens the project.
set validator {
import hashlib, json, pathlib, sys
root = pathlib.Path(sys.argv[1])
manifest_path = root / "build/control/build-inputs.json"
expected = sys.argv[2]
actual = hashlib.sha256(manifest_path.read_bytes()).hexdigest()
if actual != expected:
    raise SystemExit(f"build-inputs.json hash changed: {actual}")
manifest = json.loads(manifest_path.read_text())
bad = []
for rel, digest in manifest.items():
    path = root / rel
    if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        bad.append(rel)
if bad:
    raise SystemExit("frozen source inputs changed: " + ", ".join(bad))
print(f"PASS: {len(manifest)} frozen inputs match {actual}")
}
exec env -u PYTHONHOME -u LD_LIBRARY_PATH [file join $root .venv bin python] -c $validator $root $expected_inputs_hash

set input_manifest [file join $control build-inputs.json]
set input_manifest_hash [sha256_file $input_manifest]
set reference_hash [sha256_file $reference_dcp]
set synth_parent_dcp [file join $project_root.runs synth_1 system_wrapper.dcp]
set synth_parent_hash [sha256_file $synth_parent_dcp]
set original_opt_dcp [file join $project_root.runs impl_1 system_wrapper_opt.dcp]
set original_opt_hash [sha256_file $original_opt_dcp]
set parent_dcp $synth_parent_dcp
set parent_hash [sha256_file $parent_dcp]
if {$reference_hash ne $expected_reference_hash} { error "RC6 reference checkpoint hash mismatch: $reference_hash" }
if {$synth_parent_hash ne $expected_synth_parent_hash} { error "RC7 synth_1 parent checkpoint hash mismatch: $synth_parent_hash" }
if {$original_opt_hash ne $expected_parent_hash} { error "RC7 impl_1 optimized checkpoint hash mismatch: $original_opt_hash" }

set_param general.maxThreads 2
open_project $project_file
set synth [get_runs -quiet synth_1]
set baseline [get_runs -quiet impl_1]
if {[llength $synth] != 1 || [get_property PROGRESS $synth] ne "100%"} {
    error "Parent synthesis synth_1 is not complete"
}
if {[llength $baseline] != 1 || [get_property PROGRESS $baseline] ne "100%"} {
    error "Existing impl_1 is not complete; refusing to create an incremental run"
}
set active_impl [current_run -implementation]
if {[llength $active_impl] != 1 || [get_property NAME $active_impl] ne "impl_1"} {
    error "Active implementation run is not impl_1; refusing to change current_run"
}
set active_impl_name [get_property NAME $active_impl]
if {[llength [get_runs -quiet $run_name]] != 0} {
    error "$run_name already exists; refusing to reset or restart it"
}

set flow [get_property FLOW $baseline]
set strategy [get_property STRATEGY $baseline]
set constrset [get_property CONSTRSET $baseline]
if {$flow eq "" || $strategy eq "" || $constrset eq ""} {
    error "Could not copy FLOW, STRATEGY, and CONSTRSET from impl_1"
}

# Create a new implementation run on the existing completed synthesis run.
# impl_1 and current_run are deliberately left unchanged.
set candidate [create_run $run_name -flow $flow -parent_run $synth -constrset $constrset]
if {[get_property NAME [current_run -implementation]] ne $active_impl_name} { error "create_run changed current_run unexpectedly" }
set_property STRATEGY $strategy $candidate
set_property INCREMENTAL_CHECKPOINT $reference_dcp $candidate
set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.IS_ENABLED true $candidate
set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.ARGS.DIRECTIVE AggressiveExplore $candidate

set metadata [file join $repair_output run-metadata.json]
set channel [open $metadata w]
puts $channel "{"
puts $channel "  \"run_name\": [json_quote $run_name],"
puts $channel "  \"project\": [json_quote [file normalize $project_file]],"
puts $channel "  \"parent_run\": \"synth_1\","
puts $channel "  \"flow\": [json_quote $flow],"
puts $channel "  \"strategy\": [json_quote $strategy],"
puts $channel "  \"constraint_set\": [json_quote $constrset],"
puts $channel "  \"incremental_reference_dcp\": [json_quote $reference_dcp],"
puts $channel "  \"incremental_reference_sha256\": [json_quote $reference_hash],"
puts $channel "  \"candidate_parent_dcp\": [json_quote $parent_dcp],"
puts $channel "  \"candidate_parent_sha256\": [json_quote $parent_hash],"
puts $channel "  \"original_rc7_impl_optimized_dcp\": [json_quote $original_opt_dcp],"
puts $channel "  \"original_rc7_impl_optimized_sha256\": [json_quote $original_opt_hash],"
puts $channel "  \"build_inputs_manifest_sha256\": [json_quote $input_manifest_hash],"
puts $channel "  \"post_route_phys_opt\": true,"
puts $channel "  \"post_route_phys_opt_directive\": \"AggressiveExplore\","
puts $channel "  \"current_run_switched\": false,"
puts $channel "  \"canonical_exports_written\": false"
puts $channel "}"
close $channel
file mkdir $repair_output

puts "Launching isolated incremental implementation run $run_name from synth_1"
launch_runs $candidate -to_step write_bitstream -jobs 4
wait_on_run $candidate
set progress [get_property PROGRESS $candidate]
set status [get_property STATUS $candidate]
set candidate_dir [file join $project_root.runs $run_name]
foreach {source target} [list \
    [file join $candidate_dir runme.log] [file join $repair_output runme.log] \
    [file join $candidate_dir system_wrapper_postroute_physopt.dcp] [file join $repair_output system_wrapper_postroute_physopt.dcp] \
    [file join $candidate_dir system_wrapper_routed.dcp] [file join $repair_output system_wrapper_routed.dcp]] {
    if {[file isfile $source]} { file copy -force $source $target }
}

set channel [open $metadata r]
set metadata_text [read $channel]
close $channel
set metadata_text [string trimright $metadata_text]
set metadata_text [string range $metadata_text 0 end-1]
set metadata_text "$metadata_text,\n  \"progress\": [json_quote $progress],\n  \"status\": [json_quote $status]"
if {[file isfile [file join $repair_output system_wrapper_postroute_physopt.dcp]]} {
    append metadata_text ",\n  \"candidate_postroute_dcp_sha256\": [json_quote [sha256_file [file join $repair_output system_wrapper_postroute_physopt.dcp]]]"
}
append metadata_text "\n}\n"
set channel [open $metadata w]
puts -nonewline $channel $metadata_text
close $channel

set postroute_dcp [file join $repair_output system_wrapper_postroute_physopt.dcp]
if {[file isfile $postroute_dcp]} {
    # Open the candidate checkpoint directly. This does not select a project
    # run and keeps impl_1/current_run/canonical reports untouched.
    open_checkpoint $postroute_dcp
    report_incremental_reuse -file [file join $repair_output incremental-reuse.rpt]
    report_timing_summary -report_unconstrained -file [file join $repair_output timing.rpt]
    report_timing -max_paths 20 -path_type full -file [file join $repair_output critical-paths.rpt]
    report_utilization -file [file join $repair_output utilization.rpt]
    report_drc -file [file join $repair_output drc.rpt]
    report_methodology -file [file join $repair_output methodology.rpt]
    set setup_paths [get_timing_paths -max_paths 1 -setup]
    set hold_paths [get_timing_paths -max_paths 1 -hold]
    set setup_slack [expr {[llength $setup_paths] ? [get_property SLACK $setup_paths] : "NA"}]
    set hold_slack [expr {[llength $hold_paths] ? [get_property SLACK $hold_paths] : "NA"}]
    set extra [open $metadata r]
    set metadata_text [read $extra]
    close $extra
    set metadata_text [string trimright $metadata_text]
    set metadata_text [string range $metadata_text 0 end-1]
    append metadata_text ",\n  \"setup_slack_ns\": [json_quote $setup_slack],\n  \"hold_slack_ns\": [json_quote $hold_slack]\n}\n"
    set extra [open $metadata w]
    puts -nonewline $extra $metadata_text
    close $extra
    close_design
}

if {$progress ne "100%"} { error "Incremental implementation did not complete: $status ($progress)" }
if {![file isfile $postroute_dcp]} { error "Run completed without post-route physopt checkpoint" }
if {[llength [get_runs -quiet impl_1]] != 1} { error "Original impl_1 disappeared unexpectedly" }
if {[get_property NAME [current_run -implementation]] ne $active_impl_name} { error "current_run changed during incremental trial" }

set checksum_file [file join $repair_output SHA256SUMS]
set checksum_channel [open $checksum_file w]
foreach path [lsort [glob -nocomplain [file join $repair_output *]]] {
    if {[file isfile $path] && $path ne $checksum_file} {
        puts $checksum_channel "[sha256_file $path]  [file tail $path]"
    }
}
close $checksum_channel
puts "Incremental run complete. Candidate evidence is in $repair_output; no board export was made."
close_project
exit
