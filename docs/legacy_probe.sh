#!/usr/bin/env bash
# Blare/Bender NV3B -> VOX -> VDB porting helper.
# Uses the recovered UCSD converter. No sudo, installations, or automatic pulls.
set -euo pipefail
CONVERTER_DIR="${CONVERTER_DIR:-/home/soft/bpieczynski/soft/pyth/vdb_converter}"
VDB_IMAGE="${VDB_IMAGE:-gitlab-registry.nrp-nautilus.io/calit2-caves/convertvdb:space-weather-runtime}"
VDB_RUNTIME="${VDB_RUNTIME:-docker}"
VDB_FIELDS="${VDB_FIELDS:-density}"
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'HELP'
Usage:
  bash blare_nv3b_vdb.sh probe
  bash blare_nv3b_vdb.sh vox-to-vdb VOX_DIR NEW_OUTPUT_DIR
  bash blare_nv3b_vdb.sh convert NV3B_FILE NEW_RUN_DIR EXECUTABLE_ADAPTER

The adapter must accept two arguments: absolute NV3B path and an empty output
directory, and invoke the lab's actual NV3B-to-VOX converter. This helper does
not assume the NV3B format or the original converter's command line.
The run/output directory must not already exist.
Optional environment: CONVERTER_DIR, VDB_IMAGE, VDB_RUNTIME=docker|native,
VDB_FIELDS=density|velocity|both (default density, for a one-field test).
HELP
}
probe() {
  printf '=== HOST ===\n'
  hostname -f 2>/dev/null || hostname
  printf 'HOME=%s\n' "$HOME"
  uname -srm
  printf '\n=== PROGRAMS ===\n'
  for program in idl python3 docker podman apptainer singularity vdb_print; do
    command -v "$program" || printf '%s: not on PATH\n' "$program"
  done
  if command -v python3 >/dev/null; then
    python3 --version
    python3 - <<'PY'
import importlib.util
for m in ('numpy', 'scipy', 'pyopenvdb', 'openvdb'):
    try:
        print(m, 'available' if importlib.util.find_spec(m) else 'not available')
    except Exception as exc:
        print(m, exc)
PY
  fi
  printf '\n=== FILESYSTEM ===\n'
  df -h "$HOME"
  for root in "$HOME" /home/soft /home/soft/vtattala "$CONVERTER_DIR" /home/soft/mbracamontes/soft/UCSD_VR; do
    if [[ -d "$root" ]]; then ls -ld "$root"; else printf 'Missing: %s\n' "$root"; fi
  done
  printf '\n=== ORIGINAL VDB CONVERTER ===\n'
  if [[ -r "$CONVERTER_DIR/ascii_to_vdb.py" ]]; then
    ls -l "$CONVERTER_DIR/ascii_to_vdb.py"
  else
    printf 'Missing: %s/ascii_to_vdb.py\n' "$CONVERTER_DIR"
  fi
  printf '\n=== LOCAL DOCKER IMAGE ===\n'
  if command -v docker >/dev/null; then
    timeout 10 docker image inspect "$VDB_IMAGE" --format '{{.Id}}' 2>&1 || true
  fi
  printf '\n=== CANDIDATE SCRIPTS / SAMPLE FILES ===\n'
  for root in "$HOME" /home/soft/vtattala "$CONVERTER_DIR" /home/soft/mbracamontes/soft/UCSD_VR /home/soft; do
    [[ -d "$root" ]] || continue
    printf '\n--- %s ---\n' "$root"
    timeout 20 find "$root" -maxdepth 4 -type f -readable \
      \( -iname '*nv3*vox*' -o -iname '*vox*nv3*' -o -iname '*nv3*vdb*' \
      -o -iname '*ascii_to_vdb*' -o -iname '*to_vox*' -o -iname '*vdb*.sh' \
      -o -iname '*vox*.pro' -o -iname '*vox*.py' -o -name 'nv3b*' \) \
      -print 2>/dev/null | head -n 60 || true
  done
}
input_dir_has_files() {
  [[ -n "$(find "$1" -maxdepth 1 -type f -size +0c -print -quit)" ]]
}
convert_vox() {
  local vox="$1" out="$2" converter
  [[ -d "$vox" ]] || die "VOX directory does not exist: $vox"
  vox="$(realpath "$vox")"
  input_dir_has_files "$vox" || die "No nonempty files in VOX directory: $vox"
  [[ ! -e "$out" ]] || die "Choose a new output directory: $out"
  [[ -r "$CONVERTER_DIR/ascii_to_vdb.py" ]] || die "Original ascii_to_vdb.py not found; set CONVERTER_DIR."
  converter="$(realpath "$CONVERTER_DIR")"
  local -a flags
  case "$VDB_FIELDS" in
    density) flags=(-d);;
    velocity) flags=(-v);;
    both) flags=(-d -v);;
    *) die "Invalid VDB_FIELDS: $VDB_FIELDS";;
  esac
  case "$VDB_RUNTIME" in
    docker)
      command -v docker >/dev/null || die "Docker is unavailable. Ask lab support about its approved VDB runtime."
      docker image inspect "$VDB_IMAGE" >/dev/null || die "Image unavailable or Docker permission denied; ask lab support."
      ;;
    native) command -v python3 >/dev/null || die "Python3 missing.";;
    *) die "VDB_RUNTIME must be docker or native";;
  esac
  mkdir -p -- "$out"
  out="$(realpath "$out")"
  for flag in "${flags[@]}"; do
    printf 'Converting VOX to VDB (%s)...\n' "$flag"
    if [[ "$VDB_RUNTIME" == docker ]]; then
      docker run --rm --user "$(id -u):$(id -g)" \
        -v "$converter:/home/vdb/vdb_converter:ro" \
        -v "$vox:/home/vdb/input:ro" \
        -v "$out:/home/vdb/output" \
        -w /home/vdb "$VDB_IMAGE" \
        python3 vdb_converter/ascii_to_vdb.py -vd /home/vdb/input -od /home/vdb/output "$flag"
    else
      python3 "$converter/ascii_to_vdb.py" -vd "$vox" -od "$out" "$flag"
    fi
  done
  [[ -n "$(find "$out" -type f -name '*.vdb' -size +0c -print -quit)" ]] ||
    die "Converter returned but no nonempty .vdb files were found."
  printf '\n=== Generated VDB files ===\n'
  find "$out" -type f -name '*.vdb' -size +0c -print
  printf 'Conversion produced VDB files; inspect their grids/geometry before scientific use.\n'
}
case "${1:-}" in
  probe) [[ $# == 1 ]] || die "probe takes no arguments"; probe;;
  vox-to-vdb) [[ $# == 3 ]] || die "vox-to-vdb needs VOX_DIR and NEW_OUTPUT_DIR"; convert_vox "$2" "$3";;
  convert)
    [[ $# == 4 ]] || die "convert needs NV3B_FILE, NEW_RUN_DIR, EXECUTABLE_ADAPTER"
    [[ -f "$2" && -r "$2" && -s "$2" ]] || die "Missing/empty/unreadable NV3B sample"
    [[ ! -e "$3" ]] || die "Choose a new run directory"
    [[ -f "$4" && -x "$4" ]] || die "The executable NV3B-to-VOX adapter is required"
    input="$(realpath "$2")"; adapter="$(realpath "$4")"
    mkdir -p -- "$3/vox"
    run="$(realpath "$3")"
    printf 'Converting NV3B to VOX using %s...\n' "$adapter"
    "$adapter" "$input" "$run/vox"
    input_dir_has_files "$run/vox" || die "NV3B converter did not produce any nonempty files"
    convert_vox "$run/vox" "$run/vdb"
    ;;
  -h|--help|'') usage;;
  *) usage >&2; exit 2;;
esac
