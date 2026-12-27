# World streaming research

Accessed 2026-12-27.

- Insomniac's *Marvel's Spider-Man* postmortem treats streaming, disc layout and asset growth as the central open-world problems ([GDC Vault](https://gdcvault.com/play/1026496), [80.lv summary](https://80.lv/articles/the-gdc-talk-on-building-marvel-spider-man-s-world/)). We did not obtain its figures, so none are quoted. *Confidence: medium.*
- Godot creates meshes and shapes from raw arrays; parsing can run on worker threads and scene insertion on the main thread. *High (implemented here).*

**Design.** Collision before visuals; cells ordered by arrival time along every branch of the road
graph, not only straight ahead; hysteresis against thrashing; a resident coarse collider so a late
cell can never drop the car; a time budget for main-thread work.

`required distance = speed x p95 load latency + margin`

**Our measurement decided the cell size.** Same route, 32 s in real time, headless, on this machine:

| | 128 m, 100 mph | 128 m, 150 mph | 256 m, 100 mph | 256 m, 150 mph |
|---|---|---|---|---|
| Load latency p50 / p95 | 34 / 51 ms | 34 / 52 ms | 67 / 478 ms | 66 / 444 ms |
| Worst single main-thread step | 5.7 ms | 5.4 ms | 15.6 ms | 17.9 ms |
| Closest unloaded cell | 109 m | 97 m | 48 m | 48 m |
| Peak cell data | 22 MB | 26 MB | 28 MB | 34 MB |

**Limitations.** Headless runs do not upload to a GPU, and files were probably in the OS disk
cache. Real frames will cost more. Repeat on target hardware with a cold cache.
