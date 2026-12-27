# Known issues

**Unverified**
- No GPU frame rate, no listening test, no physical controller, no Windows run, no human player.

**World**
- A few unnamed service alleys are flawed: 7 sampled points pass through a building and 21 lack their own paving. Named streets have none.
- Roofs and trees follow a 2014 survey: anything built, raised, felled or planted since is wrong. 359 buildings could not be fitted: 288 keep a height from the map data and 71 a guess. 689 fits are approximate (dormers, or a tree overhead).
- Awnings, porches, canopies and cornices are generated, not surveyed. Dormers and bay windows are missing. **Walls, doors, windows, materials and colours are generated and do not match the real buildings.** Matching them needs openly licensed street photos.
- Roof colours are one average per roof section, scaled to nearby road surface, so they are close rather than exact. About a sixth of sections are hidden by trees or too small and have a generated colour or a brightness from laser strength.
- Paved ground under tree crowns cannot be seen and stays lawn. Dry or bare soil can be taken for paving. Stall lines, kerbs and parked cars in lots are generated. Swimming pools are not built.
- Business types come from map data that may be out of date. About a fifth of them have no matching sign.
- The railway viaduct has a bare deck without tracks.
- One building was dropped because its footprint overlapped a road.

**Car and driving**
- The V10 has a working name and no badge. Its sound is synthesised and has not been listened to. Its cabin is simpler than the Vesper's.
- Both cars share one licence plate and the same brake model.
- Rivals always drive the player's model, so a race has no mixed grid.
- The cockpit has no driver, hands or mirror reflections; its map screen is a fixed picture.
- The plate and small lamps are hard to read at low resolution.
- Kerbs are felt as steps because tyres touch at one point. There is no damage.
- In tests an AI in the player's seat won both races from last place, so rivals may be too easy.

**Traffic and people**
- Races run on closed roads without traffic: the AI rivals cannot deal with it. The proving ground has none either.
- Cars and people exist only near the player: cars within about 290 m, people within about 145 m. They have no destination.
- Traffic cars do not change lanes except to pass an obstacle, and show no damage after a crash.
- Pedestrians have simple faces and hands and do not look good within about two metres. They are not solid to traffic cars knocked loose.
- Horn, tyre and crash sounds have never been listened to.

**Browser garage** (`prototypes/garage`)
- Checked only on software rendering. Speed on a real graphics chip or phone is unknown; it lowers its own picture size, then its quality, when slow.
- The city is invented, with parked cars only: no moving traffic, people, opponents or race route. Reflections and lamp light are simplified.
- One car (the Vesper). Camber, wide wheels and extreme heights can clip the bodywork. A decal on one side only always goes on the right side.
- Horsepower, times and speeds are the prototype's own physics, not data from real cars.

**Presentation**
- Siding, stucco, roof shingle and flat-roof textures are synthesised: no free scan of the Long Island kinds was found on Poly Haven or ambientCG. The other eight surfaces are photo scans.
- Clouds are drawn at half resolution and show a faint grain at their edges.
- Grass ends 20 m from the camera at medium quality, 34 m at high; low quality has none.
- The new visuals cost more GPU time than 0.1.0 and **nobody has measured how much**. Use Settings, Quality, Low if it runs slowly.
- Godot reports a few cached resources at exit. Harmless so far.
