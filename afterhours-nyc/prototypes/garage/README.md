# Afterhours Garage (browser prototype)

One offline HTML file: build a car, tune it on a dyno, drive it through a made-up night city.
Open `dist/afterhours-garage.html` in Chrome, Edge or Safari. It loads nothing from the network.

| Command | Purpose |
|---|---|
| `npm install` | three.js and esbuild |
| `npm run build` | Writes `dist/afterhours-garage.html` |
| `npm test` | Physics, city and collision tests in Node |
| `npm run page` | Uses the built page like a player in headless Chromium (needs Playwright) |

`src/build.js` is the list of parts and slider limits. `src/sim.js` is the physics; the figures in the
garage come from running that same physics, not from a formula. `src/world.js` is the city plan,
`src/city.js` draws it. Meshes come from `assets/vehicles/` of the main game.

Keys: W S A D or arrows, Space handbrake, Shift nitrous (purge when stopped), H bounce, G drop,
C camera, T manual, Q E shift, R reset, M mute, Esc garage. A gamepad works in theory; none was tried.
