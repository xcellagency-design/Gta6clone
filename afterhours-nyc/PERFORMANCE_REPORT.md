# Performance report

Measured 2026-12-27 on 4 vCPU Xeon 2.30 GHz, 15 GiB, **no GPU**, Godot 4.8. Raw output goes to
`builds/bench/`; run `tests/run_all.sh` to repeat.

## Measured

| | Result |
|---|---|
| Whole headless scene per 120 Hz tick (budget 8.33 ms) | 1 car 0.36 ms, 2 cars 0.49, 4 cars 0.73, 8 cars 1.25 |
| Streaming at 150 mph, 128 m cells | p95 latency 52 ms; build work p95 2.2 ms, p99 3.8 ms per frame; never on fallback ground |
| Closest unloaded cell at 150 mph | 97 m |
| World data | 28 MB on disk, 26 MB peak resident at 150 mph |
| Heaviest cell | 12,126 triangles |
| Download size, Linux / Windows | 117 / 146 MB uncompressed |

The 2 ms streaming budget is overrun by one step at a time, the worst being the pavement
collider (5.4 to 7.9 ms across runs). Splitting that shape is the fix if it shows on real hardware.

## Vehicle, dry, "simulation" preset unless noted

| | |
|---|---|
| 0-60 mph | 6.5 s |
| Quarter mile | 15.0 s at 99 mph |
| Top speed | 240 km/h |
| 60-0 mph | 32.9 m with ABS, 39.0 m without, 44.5 m wet |
| Skidpad | 1.00 g; street 1.07 g; arcade 1.19 g |

These describe a fictional car in simulation, not a real one.

## Not measured

GPU frame time, video memory on hardware, cold-disk loading, any console. The software renderer
takes 300 ms or more per frame; that says nothing about a GPU. A typical street view issues about
700 to 1,350 draw calls and 0.8 to 1.9 million primitives, which is the first thing to check.
