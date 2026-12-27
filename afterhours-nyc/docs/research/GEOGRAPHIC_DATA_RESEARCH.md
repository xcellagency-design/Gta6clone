# Geographic data research

Accessed 2026-12-27.

| Source | Use | Terms | Confidence |
|---|---|---|---|
| Overture Maps 2026-12-16.0: transportation, buildings, base | Roads, footprints, land use, water, street furniture | ODbL: attribution, share-alike for derived databases ([attribution](https://docs.overturemaps.org/attribution), [buildings](https://docs.overturemaps.org/guides/buildings), [FAQ](https://overturemaps.org/about/faq/)) | High |
| Overture places | Point positions only, to guess where shops are; names are not used | Permissive; confirm per upstream source | Medium |
| USGS 3DEP 1/3 arc-second DEM | Terrain | Public domain ([record](https://data.usgs.gov/datacatalog/data/USGS:3a81321b-c153-416f-98b7-cc8e5f0e17c3)); about 0.82 m RMSE nationally ([USGS](https://www.usgs.gov/faqs/what-vertical-accuracy-seamless-3dep-dems)) | High |
| USGS 3DEP laser survey, NY Long Island 2014 | Heights, roof shapes, ridge directions, trees | [US Government public domain](https://github.com/awslabs/open-data-registry/blob/main/datasets/usgs-lidar.yaml) | High; ten years old |
| USDA NAIP aerial photos, 2022 and 2 July 2024, 0.6 m, four bands | Roof colours; paved or planted ground | [Public domain, credit asked](https://github.com/awslabs/open-data-registry/blob/main/datasets/naip.yaml); read through Microsoft Planetary Computer | High |
| NOAA aerial photos, 4 November 2012 | Used in 0.4.0, replaced by NAIP: older, and only the southern third | Open | High |
| Mapillary street photos | Candidate for facades; **not used yet** | Believed CC BY-SA: confirm first. The API needs a free access token | Open |
| KartaView street photos | Not used: `api.openstreetcam.org` presented a certificate for another host name on 2026-12-27 | Believed CC BY-SA | None |
| Google Maps, Street View, 3D Tiles | **Not used** | Extraction, tracing and derived 3D objects are barred ([policy](https://developers.google.com/maps/documentation/tile/policies)) | High |

**Accuracy of what we built.** Street layout, names and footprints come from the map data. Of 5,374
building heights, 5,015 are fitted to laser points (689 of those approximately), 24 are documented, 264
are machine-derived upstream (Microsoft) and 71 are guesses. Compared with the raw points the median
roof error is 0.24 m, and 81 % of points are within 1 m (`tools/gis/check_world.py`). The fit used the
same points, so this checks our pipeline; it is not an independent site survey. The survey is on NAD83
and the outlines on WGS84, so the points are shifted by (0.25, 1.0) m, found by matching the two.

Paved ground is where both photos show no living plants. The threshold comes from mapped roads and lawns.
Mapped car parks were not used for it, and 88 % of their area comes out paved. Only 66 to 72 % of mapped lawn
comes out green: some is bare or dry, and some is misread.

Trees are detected automatically: positions are good to about a crown radius, neighbours can merge, and
trees under about 3 m are missed. Lane counts, kerbs, facades, parked cars, stall lines, poles and most signals are
still generated from rules. Shop names are invented; only the kind of business is real.

**Recommendation.** Facades are the largest remaining gap. Use openly licensed street photos to note
storeys, material, colour and door side per building, with credit. Do not use Google imagery.
