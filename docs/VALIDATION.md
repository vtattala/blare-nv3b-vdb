# Validation record

Blare integration run, 2026-12-19:

- Python 3.11 private environment created successfully.
- NumPy, SciPy, OpenVDB 12.1.1 installed successfully.
- Actual NV3B sample: 99,054,363 bytes (not included).
- Verified two 649 × 109 × 69 volume fields and their source-surface blocks.
- Cartesian output resolution: 65.
- 137,058 valid voxel samples.
- Three VDB grids had 137,058 active voxels each.
- OpenVDB reopened the written file and checked grid names/nonempty status.
- Full conversion reported SUCCESS.

Pending: compare coordinate registration, radial range, interpolation, density normalization and scalar velocity semantics against the laboratory's original Bender/Leela output. Visual quality and scientific agreement have not yet been verified.
