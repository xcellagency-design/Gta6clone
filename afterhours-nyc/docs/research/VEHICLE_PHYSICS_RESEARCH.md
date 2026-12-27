# Vehicle physics research

Accessed 2026-12-27.

- Users report joint drift with Jolt-based vehicles ([forum](https://forum.godotengine.org/t/jolt-physics-causing-floaty-springy-joints/142182)). A ray-suspension rigid body avoids joints altogether. *Confidence: medium (anecdotal).*
- Brush-type tyre models need fewer parameters than Pacejka's Magic Formula. Combined slip can be handled by normalising both slips onto a friction ellipse ([SAE 2004-01-1064](https://doi.org/10.4271/2004-01-1064)). *High.*
- Other Godot simulators ship brush models ([GTPlanet devlog](https://www.gtplanet.net/forum/threads/gdsim-v0-4a-autocross-and-custom-setups.396400/)). *Medium.*

**What we built.** One `RigidBody3D`, four suspension rays, combined-slip tyre with relaxation
length, load sensitivity and surface/wetness grip, engine-clutch-gearbox-differential at 6 substeps
per 120 Hz tick, and ABS, traction, stability and countersteer aids scaled by JSON presets.

**Limitations.** Ray contacts are points, so a wheel reads a kerb as a step. There is no aerodynamic
yaw, tyre temperature or damage. The car is fictional, so its figures are checked for plausibility,
not against a real car. No human has judged the feel yet.
