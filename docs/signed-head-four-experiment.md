# Four-port signed-column head with balanced projection DSP use

This candidate keeps four shared-quantizer projection ports and 64-beat
projection reads, extends the signed-column LM head to all four ports,
and moves the second projection reduction level from DSPs to LUTs.
It seeks a better complete-model balance using the head LUT savings.
The preliminary DSP estimate is 1,227 of 1,248; synthesis must verify it.

Head ownership now includes HP3 and gates attention responses until all head
children drain. The public four-port test from the accepted four-head branch
is restored, including port-specific response faults, ties, logits, canaries,
IRQ ownership and drain checks. The legacy immediate-dot completion check
was replaced with bounded polling for the existing elastic reduction latency;
arithmetic, error and IRQ assertions remain. A pre-edit control run failed
that old immediate-completion assumption, independently of four-port changes.

Public control tests pass with two-query grouped attention. All 190 shared
four-port projection DMA commands pass, including checkpoint row sums and
fault/reset checks. Full layer, resource fit, routing and board validation
remain pending. The three-port-head candidate continues building separately.

Full public-layer validation passes: 20 commands, 126 stages and 434,560
exact BF16 values. Source hashes verified. Full-chip resource fit and
physical timing remain pending.
