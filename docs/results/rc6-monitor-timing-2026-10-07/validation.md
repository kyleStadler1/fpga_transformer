# Passive HP monitor OOC timing probe

Vivado 2025.2 synthesized `axi_bandwidth_monitor` out of context for
`xck26-sfvc784-2LV-c` with a 5 ns clock. The probe's timing report shows
+3.198 ns setup slack on its worst reported register-to-register path,
`ar_stall_reg[1][3]` to `overflow_reg`. This number applies only to that
register-to-register path; input paths are unconstrained in this OOC probe.
It does not close or characterize the integrated reset-to-monitor path from
the placed design, and it is not routed timing closure.

The utilization, timing, and Tcl files are archived here. Their SHA-256
hashes are `utilization.rpt`
`948f2d36bf8ae62d4f5f5c813c39bf8341a0562bdb2cd97566a400ba99b293b4`,
`timing.rpt` `e69fda754a544253760f76c830ea0e1dd2f1deec091d808a1ac09f9f38d160aa`,
and `run.tcl` `8c5fd9a2715803f722a9b1fe50f6fb0c9858d3d57fbc3d2c40fb0433597071c6`.
The measured source `rtl/axi_bandwidth_monitor.sv` SHA-256 is
`0c0d4b3601e17c4b3c031ea9c09cec20ded0f513005b35713216c0b5ba964a04`.
