set_param general.maxThreads 2
open_checkpoint build/control/project/bitnet_control.runs/impl_1/system_wrapper_placed.dcp
report_timing -max_paths 10 -nworst 1 -file build/placed_probe/critical.rpt
report_timing_summary -file build/placed_probe/summary.rpt
