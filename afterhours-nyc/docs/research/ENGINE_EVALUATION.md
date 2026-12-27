# Engine evaluation

Accessed 2026-12-27. Decision: **Godot 4.8 stable** (see DECISIONS.md, ADR-1).

| Need | Finding | Confidence |
|---|---|---|
| Current stable | 4.8 released December 2026; adds Trail3D and experimental texture mip streaming ([80.lv](https://80.lv/articles/godot-4-8-is-officially-out), [Phoronix](https://phoronix.com/news/Godot-4.8-Released), [GamingOnLinux](https://www.gamingonlinux.com/2026/12/godot-4-8-is-out-with-built-in-3d-trails-and-texture-streaming-to-save-vram/)) | High |
| Physics | Jolt is built in and the default for new projects; some joint features differ from Godot Physics ([docs](https://docs.godotengine.org/en/4.8/tutorials/physics/using_jolt_physics.html)) | High |
| Large worlds | Single precision holds up to about 8 km across; beyond that a `precision=double` build or origin shifting is needed ([docs](https://docs.godotengine.org/en/4.7/tutorials/physics/large_world_coordinates.html)) | High |
| Consoles | Porting technology donated to the Godot Foundation, planned for 2027, licensed developers only ([Godot](https://godotengine.org/article/godot-foundation-receives-donation-of-console-porting-technology-from-w4-games)) | Medium: a plan, not a product |

**Limitations.** Godot has no built-in open-world cell streaming, so this project has its own.
Unreal 5 has stronger ready-made streaming and rendering, but the brief fixes Godot, and Godot's MIT
licence, small footprint and headless mode suit automated testing.

**Not evaluated:** no side-by-side prototype in another engine was built.

**Recommendation.** Stay on 4.8.x. Do not depend on experimental texture streaming yet. Revisit
double precision when the map passes about 6 km.
