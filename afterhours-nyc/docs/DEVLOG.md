# Development log

## 2026-12-27, yards and roofs from aerial photos
- **One photo, two casts.** The 2024 photo is a mosaic: yellowish in the north, pinkish in the south. One white balance for the whole map tinted half the roofs, so each roof is scaled by the nearest 250 road samples.
- **Rounded corners doubled the world.** Smoothing thousands of yard outlines with round joins took the world from 0.85 to 2.0 million triangles. Mitred joins and a 0.9 m simplification brought it to 0.94 million.

## 2026-12-27, measured neighbourhood
- **The survey has no building class.** Classes 17 and 18 are plain and ground points from overlapping flight strips, not bridges and noise. Roofs are found by fitting flat, gable and hip shapes inside each footprint, and splitting it where one shape does not explain the points.
- **One metre off.** The survey uses NAD83 and the outlines WGS84. Sliding one over the other gave the shift.
- **Slopes looked too pale.** A roof facing a low November sun is lit about 1.6 times as strongly as the road used for calibration, so the colour is divided by that.
- **A parked car on the centre line.** Fewer random trees changed the random sequence and exposed it: kerb parking ignored tight bends. Cars now keep 2 m from every centre line.

## 2026-12-27, visual overhaul
- **Black wood.** Fences, trunks and poles were almost black in daylight. A row of props beside a plain box of the same colour showed them eight times too dark. The engine had converted linear colours from sRGB a second time.
- **Invisible trails.** Trail3D has its own vertex layout for camera-facing ribbons and needs an explicit bounding box when its material is custom.
- **Dark undersides.** The sky below the horizon was black, so shaded car panels and eaves were too. It now carries light bounced from the ground.

## 2026-12-27, second car
- **Parts inside the walls.** New roof trims did not appear, and neither did awnings that older screenshots showed. Survey fitting in 0.4.0 changed the direction of some outlines; the walls corrected for it, the parts kit did not. The tests had counted parts without asking where they were. Rays now check it: 986 of 1,271 near the start were wrong, now none of 1,657.
- **A car that drove off the test pad.** The V10 seemed to spin at top speed. It had left the end of an 8 km pad, which only the slower Vesper fitted on.

## 2026-12-27
Built the pipeline, car, world, races and menus in one day.

- **Roads were invisible.** Night scenes looked too dark, and more light did not help. An isolated scene with four ground materials showed ours rendering nothing. Cause: `POSITION` written in only one branch of the shader. Road paint now has its own shader.
- **A race could not be finished.** The first full race test stuck at gate 2 of Central Run. A waypoint had snapped to a side node, making an out-and-back spur with the gate at its tip. Routes now cut spurs, and gates slide out of corners.
- **AI crashed in the wet.** Corner speeds assumed dry grip; they now scale with it.
- **A silent test hang.** A suite that failed to load left the runner idling until its timeout. It now fails at once.
- **Cell size.** Expected 256 m to win on overhead; measurement clearly favoured 128 m.
- **Traffic.** Cars first stopped too close behind an obstacle to steer round it, then clipped it. They now leave 4.8 m behind something that will not move and swing out within a car length.
- **Denser traffic found more.** With 44 cars instead of 34, held-up cars crept over the line after the light had changed, and new cars could appear inside others near junctions. Permission to cross is now withdrawn when the light changes, and new cars are checked at the place they really take.
