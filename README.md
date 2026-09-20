# BitNet chatbot on Kria KV260 — RC2

R&D is paused at the user's request on 2026-09-20. RC2 packages the already
validated `microsoft/bitnet-b1.58-2B-4T` FPGA chatbot. The complete transformer,
KV management, vocabulary head, argmax and token scheduling run in PL; PS
handles tokenization, text I/O, initialization and transport.

## Run on Kria

```bash
cd ~/bitnet-v1-rc2
./chat.sh
```

The launcher initializes the FPGA and model and opens interactive chat.
Every response reports first-token latency, decode tok/s, generation time,
output-token count and context use. `/reset` starts a new conversation;
`/quit` exits. Cold startup takes several minutes. Later launches reuse the
verified resident model on the same boot; `./chat.sh --full-validation`
forces full reload and readback.

```bash
./chat.sh --prompt 'Hello!' --max-new-tokens 16 --results build/demo.json
```

The model/hardware context capacity is 4096 tokens including prompt/history
and generated tokens. Independent CPU token-choice checks cover the measured
8–1024-token workloads; a full 4096-token end-to-end qualification remains open.

## Measured performance

These are accepted grouped-attention workload measurements, not DDR-only limits.

| Context | RC1 decode tok/s | RC2 decode tok/s | RC2 first-token seconds |
| --- | ---: | ---: | ---: |
| 8 | 1.599 | 2.901 | 1.603 |
| 32 | 1.506 | 2.692 | 6.376 |
| 128 | 1.221 | 2.091 | 31.861 |
| 512 | 0.694 | 1.104 | 236.298 |
| 1024 | 0.441 | 0.677 | 764.318 |

Performance depends on prompt and context. This release improves every listed
context over RC1; a separate four-head experiment was faster at the shortest
contexts but slower at long contexts. RC2 uses the validated balanced design.

See [release instructions](docs/release.md), [handoff and future work](progress.md),
[Vivado project](docs/vivado-handoff.md), and [pause checkpoint](docs/rc2-pause.md).
The original performance objective remains in PERFORMANCE_GOAL.md; it is not
claimed complete. Unfinished R&D candidates are excluded from the release.
