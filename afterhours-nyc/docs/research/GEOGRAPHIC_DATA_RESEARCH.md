# Geographic data research

Accessed 2026-12-27.

| Source | Use | Terms | Confidence |
|---|---|---|---|
| Overture Maps 2026-12-16.0: transportation, buildings, base | Roads, footprints, land use, water, street furniture | ODbL: attribution, share-alike for derived databases ([attribution](https://docs.overturemaps.org/attribution), [buildings](https://docs.overturemaps.org/guides/buildings), [FAQ](https://overturemaps.org/about/faq/)) | High |
| Overture places | Point positions only, to guess where shops are; names are not used | Permissive; confirm per upstream source | Medium |
| USGS 3DEP 1/3 arc-second DEM | Terrain | Public domain ([record](https://data.usgs.gov/datacatalog/data/USGS:3a81321b-c153-416f-98b7-cc8e5f0e17c3)); about 0.82 m RMSE nationally ([USGS](https://www.usgs.gov/faqs/what-vertical-accuracy-seamless-3dep-dems)) | High |
| Google Maps, Street View, 3D Tiles | **Not used** | Extraction, tracing and derived 3D objects are barred ([policy](https://developers.google.com/maps/documentation/tile/policies)) | High |

**Accuracy of what we built.** Street layout, names and footprints come from the data. Of 5,374
building heights, 81 are documented, 3,728 are machine-derived upstream (Microsoft) and 1,565 are our
estimates; **none is a survey measurement**. Lane counts, kerbs, facades, roof shapes, trees, parked
cars, poles and most signals are generated from rules. Shop names are invented. The place is
recognisable by its layout, not by how individual buildings look.

**Recommendation.** Add Nassau County or New York State open data for lanes, addresses and trees once
its licence is confirmed. For landmarks, use the owner's own photographs or on-site notes.
