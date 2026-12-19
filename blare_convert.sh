#!/usr/bin/env bash
# Single-file experimental NV3B -> Cartesian ASCII VOX -> OpenVDB converter.
# Runs in the user's account; never uses sudo or Docker.
set -euo pipefail
input="${1:-nv3b2303.1162_00001}"
resolution="${2:-129}"
mode="${3:-full}"
[[ -s "$input" ]] || { echo "Missing NV3B: $input" >&2; exit 1; }
[[ "$mode" == full || "$mode" == vox-only ]] || { echo "Third argument must be full or vox-only"; exit 1; }
input="$(realpath "$input")"
work="$(mktemp -d "${TMPDIR:-/tmp}/nv3b-convert.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
# Use an existing compatible interpreter whenever possible.
check_imports() {
  "$1" - "$mode" <<'CHECK' >/dev/null 2>&1
import sys, numpy, scipy
if sys.argv[1] == "full":
    try:
        import openvdb as v
    except ImportError:
        import pyopenvdb as v
    assert hasattr(v.FloatGrid(), "copyFromArray")
CHECK
}
envroot="$HOME/.local/share/blare-vdb"
py=""
for candidate in "$envroot/env/bin/python" "$(command -v python3 || true)"; do
  if [[ -x "$candidate" ]] && check_imports "$candidate"; then py="$candidate"; break; fi
done
if [[ -z "$py" ]]; then
  echo "Preparing private Python/OpenVDB environment (first run only)."
  mkdir -p "$envroot"
  if command -v micromamba >/dev/null; then
    mm="$(command -v micromamba)"
  else
    mm="$envroot/bin/micromamba"
    if [[ ! -x "$mm" ]]; then
      command -v curl >/dev/null || { echo "curl unavailable; ask lab IT for a Conda OpenVDB environment."; exit 1; }
      curl --fail --location --retry 2 --connect-timeout 20 \
        https://micro.mamba.pm/api/micromamba/linux-64/latest \
        -o "$work/micromamba.tar.bz2"
      tar -xjf "$work/micromamba.tar.bz2" -C "$envroot" bin/micromamba
    fi
  fi
  packages=(python=3.11 numpy scipy)
  if [[ "$mode" == full ]]; then packages+=('openvdb=12.*'); fi
  if [[ -x "$envroot/env/bin/python" ]]; then action=install; else action=create; fi
  "$mm" "$action" -y -r "$envroot/mamba" -p "$envroot/env" -c conda-forge "${packages[@]}"
  py="$envroot/env/bin/python"
  check_imports "$py" || { echo "OpenVDB/Numpy imports failed in private environment." >&2; exit 1; }
fi
cat > "$work/convert.py" <<'PY'
import sys, re, json, math
from pathlib import Path
import numpy as np
from scipy.ndimage import map_coordinates

source=Path(sys.argv[1])
size=int(sys.argv[2])
mode=sys.argv[3]
if not 33 <= size <= 257 or size % 2 != 1:
    raise SystemExit("Resolution must be an odd number between 33 and 257 (e.g. 129).")

def read_header(path):
    meta={}
    with path.open() as f:
        for line in f:
            if not line.startswith(";"): break
            key, sep, value=line[1:].strip().partition(":")
            if sep: meta[key.strip()]=value.strip()
    return meta

h=read_header(source)
def values(key, count):
    v=h[key].split()
    if len(v)!=count: raise ValueError("Unexpected header "+key)
    return tuple(float(s) for s in v)
nl,nt,nr,ntime=(int(x) for x in values("Dimensions (nLng,nLat,nRad,nTim)",4))
if min(nl,nt,nr)<2: raise ValueError("Invalid volume dimensions")
r0,=values("Radial reference distance (AU)",1)
dr,=values("Radial resolution (AU)",1)
lat0,lat1=values("Latitude range (degrees)",2)
start,end=values("Carrington limits of array (start/end)",2)
lo,hi=values("Carrington limits of region of interest (start/end)",2)
bad,=values("Bad value flag",1)
if not (r0>0 and dr>0 and lat0<lat1 and start<=lo<hi<=end and abs(hi-lo-1)<0.001):
    raise ValueError("Unexpected coordinate extents; refusing to guess")
print("Parsing", source.name, flush=True)
raw=np.loadtxt(source,comments=";",dtype=np.float32,ndmin=2)
block=nr*nt
expected=2*block+2*nt
if raw.shape!=(expected,nl):
    raise ValueError(f"Unexpected layout {raw.shape}, expected {(expected,nl)}; refusing to guess")
vel=raw[:block].reshape(nr,nt,nl)
den=raw[block:2*block].reshape(nr,nt,nl)
# Source-surface blocks in the tested format duplicate the first radial plane.
if not (np.allclose(raw[2*block:2*block+nt],vel[0],equal_nan=True) and
        np.allclose(raw[2*block+nt:],den[0],equal_nan=True)):
    raise ValueError("Source-surface consistency check failed")
print(f"Verified two {nl} x {nt} x {nr} fields and source-surface blocks.",flush=True)
rmax=r0+(nr-1)*dr
half=size//2
spacing=rmax/half
axis=np.arange(-half,half+1,dtype=np.float64)*spacing
# Provisional orientation: index increases with Carrington coordinate; +X
# corresponds to ROI start, +Z is north, and +Y increases longitude.
# Confirm phase and radius convention with the lab before scientific use.
center=(lo+hi)/2
metadata={"source":source.name,"time":h.get("Universal time","unknown"),
          "source_shape_lng_lat_rad":[nl,nt,nr],"resolution":size,
          "voxel_size_au":spacing,"r_min_au":r0,"r_max_au":rmax,
          "longitude_roi":[lo,hi],"orientation":"provisional: +X=ROI start; +Z=north; +Y=increasing Carrington coordinate",
          "density":"source normalized density, signed; not radial de-normalized",
          "velocity":"scalar speed km/s","interpolation":"trilinear; invalid cells excluded",
          "format":"Custom Cartesian ASCII VOX v1; not the original lab VOX syntax"}
out=Path.cwd()/(source.name+"_output")
if out.exists():
    import datetime
    out=out.with_name(out.name+"_"+datetime.datetime.now().strftime("%Y%m%d_%H%M%S_%f"))
out.mkdir()
vox=out/(source.name+".vox")
# Use masks to avoid interpolating missing/bad source cells.
v_valid=np.isfinite(vel)&(~np.isclose(vel,bad,rtol=0,atol=.01))
d_valid=np.isfinite(den)&(~np.isclose(den,bad,rtol=0,atol=.01))
v_data=np.where(v_valid,vel,0).astype(np.float32)
d_data=np.where(d_valid,den,0).astype(np.float32)
v_w=v_valid.astype(np.float32)
d_w=d_valid.astype(np.float32)
del raw,vel,den,v_valid,d_valid
y,z=np.meshgrid(axis,axis,indexing="ij")
iy,iz=np.meshgrid(np.arange(-half,half+1),np.arange(-half,half+1),indexing="ij")
count=0
print("Resampling Carrington volume to Cartesian voxels...",flush=True)
with vox.open("w") as f:
    f.write("# CUSTOM_CARTESIAN_VOX_V1\n# "+json.dumps(metadata)+"\n")
    f.write("# i j k normalized_density_cm^-3 velocity_km_s^-1\n")
    for ix,x in enumerate(axis):
        radius=np.sqrt(x*x+y*y+z*z)
        mask=(radius>=r0)&(radius<=rmax)
        if not mask.any(): continue
        rv=radius[mask]
        phi=np.arctan2(y[mask],np.full(rv.shape,x))
        c=lo+(phi%(2*np.pi))/(2*np.pi)*(hi-lo)
        latitude=np.degrees(np.arcsin(np.clip(z[mask]/rv,-1,1)))
        coords=np.array([(rv-r0)/dr,(latitude-lat0)/(lat1-lat0)*(nt-1),(c-start)/(end-start)*(nl-1)])
        for i,bound in enumerate((nr,nt,nl)): coords[i]=np.clip(coords[i],0,bound-1)
        vw=map_coordinates(v_w,coords,order=1,mode="nearest",prefilter=False)
        dw=map_coordinates(d_w,coords,order=1,mode="nearest",prefilter=False)
        ok=(vw>=.99999)&(dw>=.99999)
        v=map_coordinates(v_data,coords,order=1,mode="nearest",prefilter=False)[ok]
        d=map_coordinates(d_data,coords,order=1,mode="nearest",prefilter=False)[ok]
        indices=np.column_stack((np.full(ok.sum(),ix-half),iy[mask][ok],iz[mask][ok],d,v))
        np.savetxt(f,indices,fmt=["%d","%d","%d","%.7g","%.7g"])
        count+=len(indices)
if not count: raise RuntimeError("No valid voxels")
print(f"Created {vox} ({count:,} samples)",flush=True)
# Read the actual intermediate file; no direct NV3B-to-VDB shortcut.
if mode=="vox-only":
    print("VOX-only mode complete.",flush=True)
    sys.exit(0)
try:
    import openvdb as vdb
except ImportError:
    import pyopenvdb as vdb
records=np.loadtxt(vox,dtype=np.float32,ndmin=2)
if records.shape!=(count,5) or not np.isfinite(records).all(): raise ValueError("Invalid VOX data")
ijk=(records[:,:3].astype(np.int32)+half).T
grids=[]
# Retain signed normalized density separately. Blender's density channel
# is clipped to zero for negative reconstruction artifacts.
for name,column,clip in [("density",3,True),("density_normalized_signed",3,False),("velocity",4,False)]:
    arr=np.zeros((size,size,size),dtype=np.float32)
    arr[tuple(ijk)]=np.maximum(records[:,column],0) if clip else records[:,column]
    grid=vdb.FloatGrid()
    grid.name=name
    grid.transform=vdb.createLinearTransform(voxelSize=float(spacing))
    grid.copyFromArray(arr,ijk=(-half,-half,-half))
    print(name,grid.activeVoxelCount(),"active voxels",flush=True)
    grids.append(grid)
target=out/(source.name+".vdb")
temp=out/(source.name+".part.vdb")
vdb.write(str(temp),grids=grids,metadata={"source":source.name,"conversion_metadata":json.dumps(metadata)})
check,md=vdb.readAll(str(temp))
assert {g.name for g in check}=={g.name for g in grids}, "VDB readback failed"
assert all(g.activeVoxelCount()>0 for g in check), "Empty VDB grid"
temp.rename(target)
print("SUCCESS:",target,flush=True)
print("Coordinate orientation is provisional: compare against the lab's Bender output before scientific use.")
PY
"$py" "$work/convert.py" "$input" "$resolution" "$mode"
