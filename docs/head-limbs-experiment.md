# Exact LM-head accumulation with independent columns

This experiment replaces each 315-bit feedback accumulator with ten unsigned
32-bit columns. Each column accumulates 320 beat contributions in 41 bits.
The eight lanes reduce through 42-, 43-, and 44-bit registered additions.
These widths fit individual DSP48 arithmetic paths. A ten-cycle finish pass
propagates carries between columns, then sends the low 315 bits to the existing
BF16 rounder. Products and signed alignment retain their existing pipeline.

Correctness follows from modular accumulation: a negative signed product is
represented by its two's-complement residue modulo 2**315. Zero-extending that
residue to 320 bits preserves the low 315 bits of any sum. Every per-lane
column is at most 320*(2**32-1), strictly below 2**41. Summing eight lanes is
at most 2560*(2**32-1), below 2**44. The carry into the next column is at most
2559, so a 12-bit carry and 44-bit fold addition suffice. Discarding bits above
314 at the end exactly reproduces the original accumulator, including negative
results and cancellation. The upper input column has only 27 significant bits.

All 645 arithmetic cases pass, including 414 checkpoint rows, nonfinite and
range errors, active reset, input stalls, and 81 new positive/negative/canceling
carry cases around every 32-bit boundary. The test now compares the full
315-bit accumulator before rounding as well as the BF16 output. Test vectors
are copied on insertion so later cancellation mutations cannot alter previous
cases. The exact CPU accumulator is calculated independently with Python
integers from decoded BF16 operands. Receipt: results/head-limbs-2026-09-20/.

The stream still accepts eight products per clock. Full 2560-element command
latency is 341 cycles versus 331 before; ten finish cycles are the cost of
avoiding wide carry chains. The intended benefit is smaller LUT use and better
feedback timing, enabling more ports; those benefits require synthesis, full
DMA regression, routed implementation and physical measurement. This is an
isolated branch and is not deployed. Standalone savings are recorded below; full-design fit remains unproven.


## Standalone synthesis

Source e90605b synthesizes to 9,297 LUTs, 3,400 external registers and 158 DSPs,
with +4.192 ns estimated setup slack at 100 MHz. Compared with the earlier
DSP mapping (13,772 LUTs / 10,142 external registers / 57 DSPs), this saves
4,475 LUTs, or 32.5%, per dot engine. Register counts exclude registers inside
DSP primitives. All 80 column feedback additions now map to native DSP-width
accumulators; the previous 315-bit feedback additions remained in LUTs.

This trades 101 additional DSPs and ten finish cycles for the LUT savings.
The complete four-port DMA regression and head synthesis are running. These
results suggest a four-port complete accelerator may fit but do not prove
full-design resource usage, routed timing, or a chatbot speedup.


## Complete DMA validation

The column implementation passes all 40 exact DMA cases at each of two, three,
and four ports, including five checkpoint cases per width. For the synthetic
256-row captured-logit fixture, cycles are 63,230 / 43,402 / 31,898 at two /
three / four ports. Four ports achieve 1.982x simulated speedup over two for
this fixture despite the additional carry-fold cycles. These independent AXI
models do not reproduce shared DDR contention; physical scaling is unmeasured.

The complete accelerator integration is on performance-head-four. It passes
public control tests with dynamic HP2/HP3 ownership, exact partitioned output,
read/write faults on each port, active reset, and attention after head work.
The complete four-port head synthesis is still running; no full-design fit or
frequency conclusion is justified yet.


## Complete four-port synthesis

The complete head now synthesizes to **43,114 LUTs, 18,751 external registers,
eight BRAM tiles, and 632 DSPs**, with +3.689 ns estimated setup slack at
100 MHz. All synthesis sources still match e90605b. This is smaller in LUTs
than the previous three-port DSP candidate (45,304), despite providing a fourth
stream. It costs considerably more DSPs, but remains below the device's 1,248
DSP capacity before accounting for the rest of the accelerator.

This is sufficient evidence to proceed with full implementation of the
four-port candidate after the running three-port build completes. Source-bound
reports are archived as four-port-* in results/head-limbs-2026-09-20. The
645-case mapped-netlist regression is now running separately; no functional
netlist or routed timing pass is claimed yet.


Mapped-netlist validation initially stopped during startup because the test
observed `rounder.in_valid` by hierarchy name. Vivado repurposes that internal
port in its functional netlist, connecting it to the external input stream's
valid signal; it no longer identifies the rounder's original handshake. The
mapped test now compares the full 315-bit sum at public command completion,
when the assembled sum is stable, while retaining the exact BF16 result,
errors, throughput and reset checks. The corrected run is in progress. The
initial failure does not establish an arithmetic mismatch, and no netlist
pass is claimed until the corrected run completes.


## Synthesized functional acceptance

The corrected mapped-netlist run passes all 645 cases, including 414 checkpoint
rows and 81 carry-boundary fixtures. It compares the full 315-bit sum at public
completion, exact BF16 outputs and errors, resets and stalls, and confirms the
341-cycle full-row latency. The source- and netlist-bound receipt and simulator
log are archived as mapped-results.json and mapped-xsim.log. This proves the
functional DSP mapping for these fixtures; complete routed timing and physical
four-port inference remain separate pending gates.
