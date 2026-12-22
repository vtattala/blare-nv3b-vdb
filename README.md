# Blare NV3B → VOX → OpenVDB

An independent, experimental converter for ASCII T3D NV3B heliospheric tomography volumes. It runs on Linux using a user-local Python/OpenVDB environment; Docker, Podman and administrator privileges are not required.

## Quick start on Blare

**Only one repository file is required: [`blare_convert.sh`](blare_convert.sh).** You also need the NV3B input file you want to convert.

### 1. Upload the files

Download `blare_convert.sh` from this repository. Using Bitvise SFTP, upload the script and your authorized NV3B input file to `/home/vtattala/scripts/` (or a working directory under your own home directory).

### 2. Open a terminal and navigate to the directory

```bash
cd /home/vtattala/scripts
ls -lh
```

### 3. Give the script execution permission

```bash
chmod +x blare_convert.sh
```

This only needs to be done once for that copy of the script.

### 4. Run the conversion

```bash
bash blare_convert.sh nv3b2303.1162_00001 129
```

Replace `nv3b2303.1162_00001` with the filename or path of any compatible ASCII T3D NV3B input. Quote paths containing spaces.

| Resolution | Purpose |
|---|---|
| 65 | Quick test; confirmed working on Blare |
| 129 | Standard Cartesian sampling (default) |
| 257 | Finer Cartesian sampling; more memory, time and disk space |

The resolution must be an odd integer from 33 through 257. Higher resolution does not add scientific information beyond the source tomography.

The first invocation installs missing dependencies in `~/.local/share/blare-vdb` using Micromamba and conda-forge, if necessary. This requires network access and permission to install dependencies in your own account. Subsequent invocations reuse the compatible environment. Dependencies were already installed successfully on Blare during the initial test.

### 5. Retrieve your output files

On success the script prints the generated VDB path. For the example above:

```text
nv3b2303.1162_00001_output/
├── nv3b2303.1162_00001.vox
└── nv3b2303.1162_00001.vdb
```

Use Bitvise SFTP to download the `.vdb` file and, if needed, the intermediate `.vox` file. Output folders are created in the current working directory; repeat runs append a timestamp if that folder already exists.

## Convert multiple NV3B files

Run the following in Bash from a directory containing your NV3B inputs and the script:

```bash
shopt -s nullglob
for f in nv3b*; do
    [[ -f "$f" ]] || continue
    case "$f" in *.vox|*.vdb) continue ;; esac
    bash blare_convert.sh "$f" 129 || break
done
```

Each input is converted individually; generated VOX/VDB files and output directories are skipped, and the loop stops on the first error. Only keep compatible NV3B input files matching this pattern in the working directory.

### Optional: Generate VOX only

```bash
bash blare_convert.sh nv3b2303.1162_00001 65 vox-only
```

## Repository files

| File | Purpose | Required for normal conversion? |
|---|---|---|
| `blare_convert.sh` | Complete conversion pipeline including embedded Python | Yes |
| `environment.yml` | Optional manual Conda environment configuration | No |
| `docs/FORMAT.md` | Input and intermediate file specifications | No |
| `docs/VALIDATION.md` | Test results and scientific validation notes | No |
| `docs/legacy_probe.sh` | Original diagnostic/wrapper, retained for reference | No |
| `tests/smoke_test.sh` | Synthetic-data smoke test | No |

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
