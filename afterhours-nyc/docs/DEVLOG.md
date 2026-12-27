# Development log

## 2026-12-27, visual overhaul
- **Black wood.** Fences, trunks and poles were almost black in daylight. A row of props beside a plain box of the same colour showed them eight times too dark. The engine had converted linear colours from sRGB a second time.
- **Invisible trails.** Trail3D has its own vertex layout for camera-facing ribbons and needs an explicit bounding box when its material is custom.
- **Dark undersides.** The sky below the horizon was black, so shaded car panels and eaves were too. It now carries light bounced from the ground.

## 2026-12-27
Built the pipeline, car, world, races and menus in one day.

- **Roads were invisible.** Night scenes looked too dark, and more light did not help. An isolated scene with four ground materials showed ours rendering nothing. Cause: `POSITION` written in only one branch of the shader. Road paint now has its own shader.
- **A race could not be finished.** The first full race test stuck at gate 2 of Central Run. A waypoint had snapped to a side node, making an out-and-back spur with the gate at its tip. Routes now cut spurs, and gates slide out of corners.
- **AI crashed in the wet.** Corner speeds assumed dry grip; they now scale with it.
- **A silent test hang.** A suite that failed to load left the runner idling until its timeout. It now fails at once.
- **Cell size.** Expected 256 m to win on overhead; measurement clearly favoured 128 m.
- **Traffic.** Cars first stopped too close behind an obstacle to steer round it, then clipped it. They now leave 4.8 m behind something that will not move and swing out within a car length.
- **Denser traffic found more.** With 44 cars instead of 34, held-up cars crept over the line after the light had changed, and new cars could appear inside others near junctions. Permission to cross is now withdrawn when the light changes, and new cars are checked at the place they really take.
