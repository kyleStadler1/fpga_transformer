set_param general.maxThreads 2
open_checkpoint build/control/project/bitnet_control.runs/impl_1/system_wrapper_physopt.dcp
report_timing -max_paths 20 -nworst 1 -file build/clock_path_probe/critical.rpt
