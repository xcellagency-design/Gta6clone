# Rendering research

Accessed 2026-12-27.

- SDFGI works only in Forward+, suits recent dedicated GPUs, and gets much more expensive with more cascades ([docs](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_sdfgi.html)). *High.*
- We found no measured cost for screen-space reflections on wet roads. *Gap: measure on a GPU.*

**Used here.** Forward+; clustered lights with a pooled set of street lamps near the camera and
cheap light pools further away; screen-space reflections for damp asphalt; restrained glow. Wet road
is a roughness and darkening change with puddle patches, not a mirror. The player's headlights use a
dipped-beam projector so pale cars ahead do not blow out. SDFGI is not used.

**A trap we hit.** In Godot, a shader that writes `POSITION` in any branch must write it for every
vertex. Our combined ground shader made roads invisible. Paint now has its own shader.

**Limitations.** Every image was drawn by a CPU rasteriser (Mesa llvmpipe). **There is no GPU frame
rate for this project yet.**
