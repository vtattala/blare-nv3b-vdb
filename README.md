# Blare NV3B → VOX → OpenVDB

An independent, experimental converter for ASCII T3D NV3B heliospheric tomography volumes. It runs on Linux using a user-local Python/OpenVDB environment; Docker, Podman and administrator privileges are not required.

## Quick start

Place `blare_convert.sh` and an authorized NV3B input file in a working directory on Blare.

```bash
chmod +x blare_convert.sh
bash blare_convert.sh /path/to/nv3b2303.1162_00001 65
```

The first invocation will install missing dependencies into `~/.local/share/blare-vdb` using Micromamba and conda-forge. This requires network access and permission to install dependencies in your own account. Later invocations reuse the environment.

Arguments:

- Input path (default: `nv3b2303.1162_00001`).
- Odd Cartesian grid resolution from 33 to 257 (default: 129). Use 65 for a quick test.
- Mode: `full` (default) or `vox-only`.

The output directory is created beneath the current working directory. Existing output directories are not overwritten. It contains a custom ASCII `.vox` file and, in full mode, a `.vdb` file.

## Pipeline

1. Parse the ASCII T3D NV3B header and read the two 3D scalar fields.
2. Verify expected dimensions, row counts and consistency of source-surface blocks.
3. Resample spherical/Carrington data onto a uniform Cartesian grid with trilinear interpolation, excluding missing values.
4. Write the custom ASCII VOX intermediate.
5. Read the intermediate back and write OpenVDB FloatGrids.
6. Open the VDB again and verify the expected nonempty grids before declaring success.

VDB grid names:

| Grid | Meaning |
|---|---|
| density | Normalized density clipped at zero for visualization |
| density_normalized_signed | Signed normalized density, retaining negative reconstruction values |
| velocity | Scalar solar-wind speed in km/s |

The original data are not included in this repository; use authorized lab copies. This repository does not include the laboratory's original conversion implementation. The legacy probe under `docs/` is retained for discovery/reference only.

## Successful validation on Blare

On 2026-12-19 the full converter ran on the authorized 99,054,363-byte sample `nv3b2303.1162_00001`. The input contained velocity and normalized density arrays of dimensions 649 × 109 × 69, with duplicate source-surface planes.

At resolution 65 it created 137,058 Cartesian voxel samples and three nonempty VDB grids, each reporting 137,058 active voxels. The converter reopened and validated the output through OpenVDB 12.1.1.

The test demonstrates successful format conversion and runtime operation, **not scientific equivalence** to the laboratory's original converter.

## Scientific limitations

- The longitude phase, axis orientation and radial reference convention are provisional. Compare against the established lab output and confirm with the team before scientific use.
- The VOX intermediate is a custom ASCII format, not a drop-in replacement for the lab's original ASCII VOX parser.
- Density is the source's normalized density, not radially de-normalized physical density.
- The velocity grid contains scalar speed, not a vector velocity field.
- The script currently validates the specific two-volume-plus-two-source-surface ASCII layout observed in the sample; other layouts intentionally fail rather than silently guessing.
- Changing Cartesian resolution changes sampling density; it does not add information to the original tomography.

## Tests

```bash
bash tests/smoke_test.sh vox-only
# Optional full VDB integration test (requires OpenVDB or environment setup):
bash tests/smoke_test.sh full
```

The smoke test generates a small synthetic non-research NV3B fixture, converts it and checks output bytes and headers. Full mode additionally uses the converter's VDB readback.

See [format notes](docs/FORMAT.md) and [validation notes](docs/VALIDATION.md).

No license for redistribution of research inputs or laboratory-owned code is implied. Check project/data ownership and permissions before publishing.
