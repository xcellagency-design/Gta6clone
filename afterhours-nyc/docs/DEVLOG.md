# Development log

## 2026-12-27
Built the pipeline, car, world, races and menus in one day.

- **Roads were invisible.** Night scenes looked too dark, and more light did not help. An isolated scene with four ground materials showed ours rendering nothing. Cause: `POSITION` written in only one branch of the shader. Road paint now has its own shader.
- **A race could not be finished.** The first full race test stuck at gate 2 of Central Run. A waypoint had snapped to a side node, making an out-and-back spur with the gate at its tip. Routes now cut spurs, and gates slide out of corners.
- **AI crashed in the wet.** Corner speeds assumed dry grip; they now scale with it.
- **A silent test hang.** A suite that failed to load left the runner idling until its timeout. It now fails at once.
- **Cell size.** Expected 256 m to win on overhead; measurement clearly favoured 128 m.
