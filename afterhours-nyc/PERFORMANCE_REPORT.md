# Performance report

Measured 2026-12-27 on 4 vCPU Xeon 2.30 GHz, 15 GiB, **no GPU**, Godot 4.8. Raw output goes to
`builds/bench/`; run `tests/run_all.sh` to repeat.

## Measured

| | Result |
|---|---|
| Whole headless scene per 120 Hz tick (budget 8.33 ms) | 1 car 0.43 to 0.54 ms, 2 cars 0.67 to 0.79, 4 cars 0.97 to 1.32, 8 cars 1.6 to 2.4 |
| Traffic, 44 cars / pedestrians, 30 people, per tick | 0.31 to 0.56 ms / 0.23 to 0.47 ms |
| Streaming at 150 mph, 128 m cells | p95 latency 102 ms; build work p95 3.1 ms, p99 7.4 ms per frame; never on fallback ground |
| Closest unloaded cell at 150 mph | 80 to 109 m |
| Grass and leaves for all 46 tiles at start | 96,148 instances, 100 to 130 ms on worker threads |
| World data | 30 MB on disk, 26 MB peak resident at 150 mph |
| Heaviest cell | 12,126 triangles |
| Download size, Linux / Windows | 151 / 180 MB uncompressed |

The 2 ms streaming budget is overrun by one step at a time, the worst being the pavement
collider (10 to 20 ms in the last pair of runs, up to 47 ms with other work on the machine; it was
5.4 to 7.9 ms in 0.1.0). Timings on this shared machine vary a lot: 0.1.0 and 0.2.0 run back to back
cost the same per tick, so the scene rows above are wider than in 0.1.0 because of the machine. Splitting that shape is the fix if it shows on real hardware.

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
takes seconds per frame; that says nothing about a GPU. 0.3.0 adds motion blur, traffic and people on top of 0.2.0. **0.2.0 is heavier than 0.1.0** (volumetric
clouds, window rooms, grass, particles, 33 MB of surface textures) and its draw calls have not been
recounted. Check these first on real hardware, at each quality setting.
