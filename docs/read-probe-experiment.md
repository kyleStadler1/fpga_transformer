# Sustainable multiport DDR measurement

The performance goal needs a practical aggregate DDR ceiling, measured with
the intended access pattern. The legacy port_bandwidth_bench uses two-bit
weights and two ports; it cannot establish the new four-port radix-3 ceiling.

`rtl/multiport_read_probe.sv` launches up to four independent AXI readers
simultaneously. Each port has its own address and length. All sinks are always
ready, eliminating transformer arithmetic from the measurement. Burst length
and outstanding request count are parameters, initially matching the production
readers (16 beats, eight outstanding). It exposes per-port beats, cycles,
address stalls, sink stalls, memory wait, AXI errors and 128-bit XOR checksums.
The shared cycle window runs through the last reader completion, including
control overhead. Calculate delivered bandwidth as sum(beats)*16*clock/cycles;
do not sum per-port bandwidths measured over different time windows.

Descriptors are restricted to reserved DDR and validated atomically before
any read. No write interface exists. Invalid/disabled lanes produce no traffic.
Errors are retained while issued traffic drains. Reset is valid only when the
fabric is reset too or quiescent. Checksums are diagnostics, not cryptographic
integrity checks or a replacement for count/error validation.

Run `.venv/bin/python -m tools.sim_read_probe`. The source-bound simulation
passes 20 commands: all 15 nonempty masks, empty-mask rejection, an out-of-range
port, misaligned length, injected AXI response errors, and recovery. Independent
per-port responders stall addresses/data; transactions cross 4 KiB boundaries.
The tests check exact checksums, beats, burst legality and drain. This is not a
physical bandwidth result and does not prove hardware timing.

Next: add AXI-Lite control and build a separate probe firmware using the same
PS HP ports/interconnect/clock as the candidate. Add a host runner to sweep
port masks, simultaneous streams, representative projection/head/KV addresses,
lengths, burst/outstanding settings and repetitions. Validate data against PS
memory, archive source/firmware/clock receipts, then calculate sustainable
aggregate throughput and compare against measured chatbot traffic. Restore
accepted chatbot firmware after measurements. No board firmware changed yet.

The separate `read_probe_registers` AXI-Lite frontend passes tests with a mock
backend: AW/W in either order, delayed channels, response backpressure, byte
strobes, four descriptor banks, counter/checksum readback, invalid addresses,
and launch/descriptor rejection during busy. Run
`.venv/bin/python -m tools.sim_read_probe --registers`.

Register map: identity/version/clock/scratch at 0x00/04/08/0c; command/status
at 0x10 (write bit 0 to launch); total cycles at 0x14; mask at 0x18;
outstanding/burst settings at 0x1c; free-running clock counter at 0x20.
Status bits 0/1/2/3 are busy/done/invalid-command/pending-launch, with the
four AXI error bits at 8..11. Port p occupies 0x100+0x40*p: address low/high
at +0/+4, length +8, cycles/beats/address-stalls/data-stalls/memory-wait at
+0x10/+14/+18/+1c/+20, four checksum words at +0x24..30. Unknown/unaligned
accesses return SLVERR; configuration writes during busy are rejected.
The clock parameter must match the eventual generated probe clock.

The frontend and reader still need integration and an integrated test before
building firmware. Existing tests cover them separately, not a complete board
control path. No physical bandwidth is claimed.

The `read_probe_control` integration now passes all 20 commands through
AXI-Lite and four real readers. Independent responders verify data, beats,
burst boundaries and response-error draining; counters/checksums are read
back over AXI-Lite. Busy descriptor writes and duplicate starts are rejected.
Run `.venv/bin/python -m tools.sim_read_probe --control`. The source-bound
receipt is archived. Board wrapper, physical timing and measurements remain.

The flattened board wrapper passes all 20 integrated commands through the
same four AXI interface names used by the accelerator. The test also asserts
that no AXI write address or data is issued. Run `--wrapper` with the simulator.

A separate project script preserves the accelerator HP-port/interconnect and
100 MHz MMCM topology. Build via Vivado `scripts/build_read_probe.tcl` with
`-tclargs synth`, then `-tclargs implement`. Source manifests prevent using
changed inputs between phases; final setup/hold and clock checks gate artifacts.
Physical build, firmware packaging, host runner and board measurements remain.

Initial project generation rejected the SystemVerilog top wrapper: Vivado
module-reference tops require Verilog. The thin flattened wrapper is now
`read_probe_wrapper.v`; all 20 integrated tests still pass. The failed build
is preserved under `build/read-probe-sv-reference-rejected`; a fresh build
will use the corrected file type and a new input manifest.

Host runner: `make -C ps read_probe_bench`, then on the board with accepted
DRP1 firmware, `sudo ./ps/read_probe_bench results.json BYTES OFFSET0 OFFSET1
OFFSET2 OFFSET3 [REPEATS]` (one command line). Offsets are relative to reserved
DDR, 16-byte aligned; length is a multiple of 16, up to 128 MiB per port.
Use actual projection/head/KV addresses from the model manifest for intended
patterns. Overlapping offsets are allowed for explicit shared-stream tests.

The runner maps source regions read-only, obtains independent PS checksums,
checks nominal against observed PL clock, sweeps all 15 nonempty masks,
and records the common cycle window plus per-port counters. It verifies exact
beats, checksum agreement, zero sink stalls, and unchanged source checksums
afterward. Errors/timeouts abort without a final passed result. No DDR writes
or model reloads are performed. These measurements still need source/firmware
receipts and representative addresses before establishing a practical ceiling.

Native compilation passes with warnings as errors. Run
`.venv/bin/python -m tools.test_read_probe_host` for 30 mock trials, rejection
of bad beats/checksum/AXI responses, and five invalid argument cases. The mock
rejects any writable memory mapping. This tests host acceptance, not physical
bandwidth; no board result exists yet.

Vivado synthesis also rejects unpacked-array connections across a Verilog
module boundary. The Verilog wrapper now connects only flat ports to a
SystemVerilog adapter (`read_probe_flat.sv`), which owns the internal arrays.
Simulation compiles the top as Verilog, matching the actual build, and all
20 wrapper commands pass. The failed source manifest/log are archived; the
failed project remains under `build/read-probe-array-boundary-rejected`.
A small `scripts/synth_read_probe_wrapper.tcl` run checks this mixed-language
synthesis boundary before another full project build; timing is not its scope.

`tools.package_read_probe` prepares a distinct `bitnet-read-probe` xmutil
package only after verifying all recorded sources and physical artifacts,
input-manifest agreement, 100 MHz clock and setup/hold acceptance. It retains
the existing UIO name so the host library can discover the aperture; DRP1
identity prevents confusing the probe with accelerator firmware. Packaging
records its own script hash as well as the physical build receipt.

Six synthetic receipt tests pass (valid receipt, source/artifact tampering,
missing artifact, negative timing and input mismatch). An actual package
attempt correctly refuses the currently incomplete build. No firmware package
or board bandwidth result has been produced yet.

`tools.read_probe_cases MANIFEST --output PLAN [--layers 0 14 29]` derives
exact contiguous row partitions for both two and four projection ports.
The production manifest yields 420 cases over 210 matrices and 417,546,240
weight bytes per decoder pass. A first/middle/last-layer plan has 42 cases.
The planner validates ABI, row stride, byte counts, bounds and partitionability;
five tests cover partition coverage and invalid layouts/layer selections.
The quick plan and full-plan hashes are archived as plans, not measurements.

Each case identifies `primary_mask`, the mask that matches the intended
partition count. Other masks emitted by the host runner are diagnostics;
do not treat them as equivalent two-/four-port model workloads. These cases
cover projections only. LM-head column-stride and KV access patterns still
need separate representative measurements before a whole-model DDR ceiling
can be claimed.

Full probe project synthesis now completes successfully, with source inputs
verified. The control core uses 2,846 LUTs and 2,494 registers, no BRAM/DSPs;
interconnect is additional. Physical implementation is running. Read-only
board preflight confirms the original boot ID, operating bitnet-control app,
matching saved grouped-three deployment manifests and no active benchmark.
No firmware was changed and no new full-DDR validation is claimed.

Full probe implementation passes 100 MHz timing: setup +4.174 ns, hold
+0.011 ns. Physical source/artifact verification passes, and the distinct
`bitnet-read-probe` xmutil firmware package is produced. Timing, utilization,
build receipt and firmware manifest are archived. Deployment, native board
checks and actual bandwidth measurements remain pending; the chatbot
firmware is still loaded.

First physical smoke session passes all 15 masks on a layer-0 Q projection
partition, after a native AArch64 warnings-as-errors build. Source/package
hashes match. Observed probe clock is 99.996553 MHz; measured payload rates
for masks 1/3/15 are 1.50488/3.00907/6.01510 GB/s. The mask-15 smoke case
repeats addresses from a two-port partition plan; do not present it as the
final four-way production sweep or a whole-model ceiling.

The session restored the accepted chatbot firmware. Its post-restore smoke
check passes 1,024 MMIO round trips, 100.004 MHz clock and IRQ delivery.
The broader first/middle/last-layer plan is now running with three repeats;
its complete receipt and restoration are still pending.

Full production sweep passes 420 cases / 18,900 trials with three repeats,
covering every projection matrix in all 30 layers. Chatbot firmware was
restored. Source, firmware, plan and individual result hashes are verified;
raw results and plans are archived as board-full-raw.tar.gz (quick equivalent
also retained). Extract the archive and run tools.read_probe_summary on its
plan.json and directory to reproduce the result. Five summary tests cover
weighted aggregation and rejected incomplete/layout/checksum/restoration data.

Measured aggregate payload bandwidth, summing bytes over summed measured
read time for the intended partition mask:

| Projection ports | Sustained GB/s | Interface ceiling GB/s | Fraction | Weight-read time per decoder pass |
| --- | ---: | ---: | ---: | ---: |
| 2 | 3.01019 | 3.2 | 94.068% | 0.138711 s |
| 4 | 6.01228 | 6.4 | 93.942% | 0.069449 s |

These are actual contiguous projection reads with 16-beat bursts and eight
outstanding requests at 100 MHz. They exclude transformer arithmetic,
activations/scales, LM-head column reads and KV traffic, and therefore are
not an overall chatbot tok/s ceiling. Larger bursts are a worthwhile next
memory experiment; the remaining ~6% interface gap is not yet attributed
solely to a specific cause. End-to-end speed still requires deploying the
wider accelerator and profiling the same contexts.
