# Input and intermediate formats

## NV3B ASCII input

Semicolon-prefixed header lines followed by rows of whitespace-delimited floating-point values.

The supported input has a header declaring Dimensions (nLng,nLat,nRad,nTim). Its numeric rows are structured as:

1. Velocity: nRad × nLat rows, each with nLng values.
2. Normalized density: nRad × nLat rows, each with nLng values.
3. Source-surface velocity: nLat rows.
4. Source-surface normalized density: nLat rows.

The latter two blocks must match the first radial planes within numerical tolerance. The time dimension is metadata for the observed single-frame layout, not another array axis in the sample.

Coordinates are calculated using header radial distance/resolution, latitude range and Carrington array/region limits. Assumed orientation: +X is ROI start; +Y increases Carrington coordinate; +Z is north. This requires confirmation against the lab implementation.

## Custom Cartesian VOX v1

First line: `# CUSTOM_CARTESIAN_VOX_V1`

Second line: a JSON comment with input name, time, dimensions, grid spacing, radial bounds, longitude ROI, orientation and field semantics.

Third line: column names.

Data lines contain five whitespace-delimited fields:

```text
i j k normalized_density_cm^-3 velocity_km_s^-1
```

Voxel indices are centered around zero; world coordinates are index times the voxel spacing in AU. Invalid source samples are excluded. This format is specific to this converter.

## OpenVDB

Three FloatGrids written with a uniform AU-scale linear transform and the same centered index coordinate system, and file-level metadata describing the conversion. The final filename is only assigned after readback checks succeed.
