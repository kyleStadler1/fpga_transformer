# RC6 bank-valid 200 MHz post-route timing receipt

The Vivado 2025.2 timing summary is from `system_wrapper` at Physopt postRoute
on `xck26-sfvc784-2LV-c`, with the 200 MHz PL clock. It reports WNS -0.306 ns,
2,365 failing setup endpoints, WHS +0.009 ns, and WPWS +1.000 ns. The -0.306 ns
setup slack exceeds the explicit -0.25 ns allowance by 0.056 ns, so this
candidate is rejected for deployment under the current timing policy.

The placed-utilization report is also archived here; it is a placed resource
snapshot, not a post-route utilization report. The implementation has now exited with the strict timing gate failed (exit 1).
The canonical final `build/control/timing.rpt` is also archived here and reports
the same Physopt postRoute result. No candidate export/package/deployment or
board run is claimed, and no performance gain is measured.

RC5 remains the accepted rollback. The selected next trial is the merged-head
250 MHz branch, `performance-rc6-head-merged`; results for that candidate are
tracked separately.

The post-route-physopt summary SHA-256 is
`c7abdbafe176b547bfb227c39e937e319c120c1cb7ed472884a257201318f7dc`; the canonical final timing summary SHA-256 is
`45ae49cd755614d07336f0520d88ceb474683cee75f6353ee9e1f8065fc758db`; the
placed-utilization report SHA-256 is
`5f76e823aa7c2339274d1d7b0bdf94ce533fe7faf060981118bea9063249bbda`.
The source input manifest is archived at
`../rc6-bank-valid-2026-10-07/synthesis-inputs.json`, SHA-256
`b148a7b3f6ea5b2d5fd8eb753f9d9576b84bd2461cd8286b6bbc044452c08822`.
