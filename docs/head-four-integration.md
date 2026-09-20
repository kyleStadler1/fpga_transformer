# Four-port head with DSP-width exact accumulation

This candidate starts from the three-port integration at ffd201b and replaces
the dot arithmetic with the column accumulator from performance-head-limbs at
e90605b. It allocates all four HP interfaces to the head during head execution.
HP2 and HP3 return to vector and attention DMA after all head children drain.
The shared head busy interval gates response handshakes to the active owner.
The original layer/controller exclusion rules continue to prevent competing
commands from accessing the borrowed ports.

The memory layout, numerical contract, public registers, and chat interface
are unchanged. Standalone dot validation on the source branch passes 645 cases
including full 315-bit sums and carry boundaries. Complete head DMA tests on
that branch pass 40 cases at each of two, three, and four ports, including
checkpoint rows, stalls, exact logits/argmax, and AXI faults.

The integrated public control simulation passes all existing engine and
generation cases plus a 27-row head fixture that exercises every port. It
checks exact captured logits, lowest-row ties, partition write ownership and
canaries, and separate read and write errors on each of the four ports.
Competing vector and attention starts and acknowledgements are rejected while
the head owns their ports. An active reset interrupts a four-port command.
Attention runs again after head tests to verify HP3 is returned correctly.
The source-bound control receipt is in results/head-four-2026-09-20/.

This candidate is not deployed. Full implementation waits for the running
three-port build and standalone four-port synthesis; mapped arithmetic and
full routed timing/correctness are mandatory before board activation. Do not
infer a chatbot speedup from RTL tests or standalone resource estimates.

## Staged implementation

The build driver accepts `-tclargs synth` to create the same Vivado project and
run synthesis with one worker. It leaves no completed build receipt. Once the
other implementation job has finished, `-tclargs implement` verifies every
recorded source hash, requires completed synthesis and an implementation run
that has not started, then runs the original setup/hold and package gates.
The default `all` mode retains the complete fresh-build behavior. Four host
tests pass, including rejection of changed inputs between stages and refusal
to treat a synthesis-only result as accepted firmware.

Run from this checkout, with `-tclargs` last:

```bash
/tools/Xilinx/2025.2/Vivado/bin/vivado -mode batch -source scripts/build_control.tcl -tclargs synth
/tools/Xilinx/2025.2/Vivado/bin/vivado -mode batch -source scripts/build_control.tcl -tclargs implement
```

Do not invoke either phase on an already-running project. An interrupted
implementation requires inspection of the actual worker and its checkpoint;
the `implement` phase deliberately refuses to reset or restart existing work.
