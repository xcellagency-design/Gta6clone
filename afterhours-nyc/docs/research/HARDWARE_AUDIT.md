# Hardware audit

Measured 2026-12-27 in the development container. Your own computer was not inspected.

| | |
|---|---|
| CPU | 4 vCPU, Intel Xeon 2.30 GHz |
| Memory / disk | 15 GiB / about 56 GB free |
| GPU | **None.** Vulkan runs on Mesa llvmpipe (CPU) |
| Audio, controller | None |
| OS and tools | Ubuntu 24.04.5, Python 3.13, Node 22, gcc 13.3, git-lfs, ffmpeg |
| Installed for this project | Godot 4.8 and export templates (SHA-512 verified), Blender 5.3.1 as the `bpy` module, Mesa Vulkan driver |

**This machine can verify:** physics, streaming logic, races, saves, asset builds, still images,
exports, and the Linux build starting.

**It cannot verify:** GPU frame rate, sound by ear, real controllers, running the Windows build, or
any console.

**Recommendation.** Get the first real frame-rate figures from a desktop with a mid-range GPU.
