#!/usr/bin/env bash
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
cd "$work"
python3 - <<'PY'
from pathlib import Path
header = """; synthetic test only
; Bad value flag: -9999.9990
; T3D_header, v1.04 FOR
; Universal time: 2000:001:00:00:00.000
; Carrington limits of array (start/end): 0 3
; Carrington limits of region of interest (start/end): 1 2
; Latitude range (degrees): -90 90
; Radial reference distance (AU): 0.1
; Radial resolution (AU): 0.1
; Dimensions (nLng,nLat,nRad,nTim): 9 5 3 1
"""
def rows(value, n):
    return (" ".join([str(value)]*9) + "\n") * n
Path("nv3b_synthetic").write_text(header+rows(400,15)+rows(5,15)+rows(400,5)+rows(5,5))
PY
bash "$repo/blare_convert.sh" nv3b_synthetic 33 "${1:-vox-only}"
out="nv3b_synthetic_output"
test -s "$out/nv3b_synthetic.vox"
grep -q '^# CUSTOM_CARTESIAN_VOX_V1' "$out/nv3b_synthetic.vox"
python3 - <<'PY'
from pathlib import Path
import math
f=Path("nv3b_synthetic_output/nv3b_synthetic.vox")
n=0
for line in f.open():
    if line.startswith("#"): continue
    x,y,z,d,v=map(float,line.split())
    assert all(math.isfinite(a) for a in (x,y,z,d,v))
    assert abs(d-5)<1e-4 and abs(v-400)<1e-3
    n+=1
assert n>0
print(f"Smoke test passed: {n} voxels")
PY
if [[ "${1:-vox-only}" == full ]]; then test -s "$out/nv3b_synthetic.vdb"; fi
