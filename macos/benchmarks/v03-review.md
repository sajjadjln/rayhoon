# Rayhoon 0.3.0 performance check

The final03 run used the same executable as the installed copy. The harness performs 10,000 rankings, 1,000 edits through layout, and 100 panel show, focus and hide cycles. It waits six seconds after dismissal, verifies that the field editor and sampler are inactive, then measures process CPU as a percentage of one core. The operating system scheduled the final sample after about 63 seconds.

| Measurement | 0.2.0 rerun | 0.3.0 final |
| --- | ---: | ---: |
| Hidden CPU | 0.265% | 0.058% |
| Focus failures | 100/100 | 0/100 |
| Ranking p95 | 0.008 ms | 0.021 ms |
| Edit through layout p95 | 9.54 ms | 9.76 ms |
| Show, focus and dismiss p95 | 134.35 ms | 58.24 ms |
| Hidden footprint | 28.05 MiB | 33.78 MiB |

The old rerun hit the 120 ms focus timeout. The earlier release run under different load had no focus failures and a 16.23 ms p95 cycle. This comparison cannot establish a speedup for successful opens. The final run observed 92% system CPU at the visible sample. These timings exclude keyboard hardware, display presentation and animation frame pacing. Pulse and selection animation timing are unchanged.

The uninstall smoke test checks action availability, filtering and bundle identity without executing the destructive action. Raycast was separately moved to Trash through FileManager after the shortcut migration.
