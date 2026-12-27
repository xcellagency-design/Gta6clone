# AFTERHOURS NYC

An original open-world street-racing prototype in Godot 4.8, set in a streamed 2.2 km² slice of the
real Valley Stream, New York, around North Central Avenue.

![Night race on North Central Avenue](docs/screenshots/race.jpg)

| | |
|---|---|
| ![A street by day](docs/screenshots/residential_day.jpg) | ![Shops at night](docs/screenshots/shop_night.jpg) |
| ![Tyre spray on a wet road](docs/screenshots/wet_road.jpg) | ![Garage](docs/screenshots/garage.jpg) |
| ![Traffic at a signal](docs/screenshots/street_day.jpg) | ![Traffic in the rain](docs/screenshots/street_rain.jpg) |

**What you can do now:** drive one original car through a neighbourhood with traffic and pedestrians or on a proving ground, race
AI opponents in three events, earn money, fit parts, tune and paint the car, change the weather, and
save progress. See [PROJECT_STATUS.md](PROJECT_STATUS.md) for what is tested and what is missing.

**Browser garage:** [prototypes/garage](prototypes/garage) is one HTML file to build, tune and test drive a car on a phone or laptop.

| | |
|---|---|
| ![Browser garage](docs/screenshots/browser_garage.jpg) | ![Browser test drive](docs/screenshots/browser_drive.jpg) |

## Run it

```bash
tools/setup/install_godot.sh          # pinned, checksum-verified Godot 4.8 (Linux); or install 4.8 yourself
godot --path . --import               # first time only
godot --path .                        # play
godot --path . -- --start=central_run # straight into: free, proving_ground, shakedown, central_run, sunrise_loop
```

## Controls

**Esc opens the menu. H shows this list while you drive.**

| | Keyboard | Controller |
|---|---|---|
| Menu, pause | Esc | Start |
| List of controls | H | D-pad down |
| Throttle / brake, hold to reverse | W / S or arrows | RT / LT |
| Steer | A / D or arrows | Left stick |
| Handbrake | Space | A |
| Recover car | R | Y |
| Next camera / look back | C / B | Right stick click / X |
| Shift down / up, automatic on/off | Q / E, G | LB / RB |
| Lights | L | D-pad up |
| Traffic off to heavy, motion blur | T, M | |
| Weather and time, mph or km/h | F4, U | |
| Telemetry, streaming overlay | F1, F2 | |
| Hide display, screenshot | F3, F12 | |

## More

[Architecture](docs/ARCHITECTURE.md) · [Build and test](docs/BUILDING.md) ·
[Decisions](DECISIONS.md) · [Roadmap](ROADMAP.md) · [Known issues](KNOWN_ISSUES.md) ·
[Performance](PERFORMANCE_REPORT.md) · [Licences](LICENSES.md) · [Research](docs/research)

Map data © OpenStreetMap contributors, Overture Maps Foundation. Elevation: USGS 3DEP.
