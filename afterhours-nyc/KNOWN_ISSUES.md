# Known issues

**Unverified**
- No GPU frame rate, no listening test, no physical controller, no Windows run, no human player.

**World**
- A few unnamed service alleys are flawed: 7 sampled points pass through a building and 21 lack their own paving. Named streets have none.
- Building heights are mostly machine-derived or estimated. Facades are generated and do not match real buildings.
- One building was dropped because its footprint overlapped a road.
- Some trees stand in rows where the data has only a wooded area.

**Car and driving**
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

**Presentation**
- Siding, stucco, roof shingle and flat-roof textures are synthesised: no free scan of the Long Island kinds was found on Poly Haven or ambientCG. The other eight surfaces are photo scans.
- Clouds are drawn at half resolution and show a faint grain at their edges.
- Grass ends 20 m from the camera at medium quality, 34 m at high; low quality has none.
- The new visuals cost more GPU time than 0.1.0 and **nobody has measured how much**. Use Settings, Quality, Low if it runs slowly.
- Godot reports a few cached resources at exit. Harmless so far.
