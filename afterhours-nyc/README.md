# AFTERHOURS NYC

An original open-world street-racing prototype in Godot 4.8, set in a streamed 2.2 km² slice of the
real Valley Stream, New York, around North Central Avenue.

![Night race on North Central Avenue](docs/screenshots/race.jpg)

| | |
|---|---|
| ![A street by day](docs/screenshots/residential_day.jpg) | ![Shops at night](docs/screenshots/shop_night.jpg) |
| ![Tyre spray on a wet road](docs/screenshots/wet_road.jpg) | ![Garage](docs/screenshots/garage.jpg) |

**What you can do now:** drive one original car around the neighbourhood or a proving ground, race
AI opponents in three events, earn money, fit parts, tune and paint the car, change the weather, and
save progress. See [PROJECT_STATUS.md](PROJECT_STATUS.md) for what is tested and what is missing.

## Run it

```bash
tools/setup/install_godot.sh          # pinned, checksum-verified Godot 4.8 (Linux); or install 4.8 yourself
godot --path . --import               # first time only
godot --path .                        # play
godot --path . -- --start=central_run # straight into: free, proving_ground, shakedown, central_run, sunrise_loop
```

## Controls

| | Keyboard | Controller |
|---|---|---|
| Throttle / brake, hold to reverse | W / S | RT / LT |
| Steer | A / D | Left stick |
| Handbrake | Space | A |
| Reset car | R | Y |
| Next camera / look back | C / B | Right stick click / X |
| Shift up / down, automatic on/off | E / Q, G | RB / LB |
| Telemetry / streaming overlay | F1 / F2 | |
| Hide display, weather, lights, mph/kmh | F3, F4, L, U | D-pad up (lights) |
| Pause | Esc | Start |

## More

[Architecture](docs/ARCHITECTURE.md) · [Build and test](docs/BUILDING.md) ·
[Decisions](DECISIONS.md) · [Roadmap](ROADMAP.md) · [Known issues](KNOWN_ISSUES.md) ·
[Performance](PERFORMANCE_REPORT.md) · [Licences](LICENSES.md) · [Research](docs/research)

Map data © OpenStreetMap contributors, Overture Maps Foundation. Elevation: USGS 3DEP.
