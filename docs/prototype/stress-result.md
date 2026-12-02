# Task 6.6 stress test result

Run by the owner on their own phone. Run mode (debug or release) is unknown.

## Raw text

```
STRESS_RESULT buildings=30 fps_avg=59.8
Tps_worst1pct=45.0 frames=603 seconds=10.1
device=iPhone19,4 10s=2/.2.1
pieces_per_tile_side=2 max_parts_per_stage=38
```

## Reading

| Field | Value |
|---|---|
| Buildings | 30 |
| Average fps | 59.8 |
| Worst 1% fps | 45.0 (typed `Tps_worst1pct`; read as fps worst 1%) |
| Frames / time | 603 frames over 10.1 s |
| Device | iPhone19,4 |
| Pieces per tile side | 2 |
| Max parts per stage | 38 |

The `10s=2/.2.1` field is unclear. It is not interpreted.

## Against the spec

- R25.9 (requirements.md): measure at 30 staged buildings on a device, and record the result before the detail number is raised. This file is that record. 30 buildings were run.
- R25.6 and design.md (`art.partsLimit` = 40): parts per building start near 40. Max 38 is under 40. Pass.
- Pieces per tile side: 2 is the starting value in R25.6. As specified.
- Frame rate: no numeric target exists. R25.9 and design.md open question 20 only say to measure. So there is no pass or fail on fps. For reference, 59.8 average is close to 60.

## Caveats

- Debug or release is unknown. Debug builds are usually slower, so a debug run would be a safe lower bound. This is not confirmed.
- The run was 10.1 s only.
