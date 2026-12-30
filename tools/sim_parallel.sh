#!/bin/bash
# tests/sim.lua over many seeds, a few at a time on every core, with the results added up.
# Usage: tools/sim_parallel.sh GAMES FIRSTSEED [any sim.lua options]
#   tools/sim_parallel.sh 400 1 --bot clever --depth 10
# --depth 10 stops each run on arriving at floor 10: the same "reached floor 10" in about half the time.
# One bot at a time (--bot). JOBS=3 uses fewer cores. Exits 1 if any seed crashed.
cd "$(dirname "$0")/.." || exit 1
games=${1:?games}; first=${2:?first seed}; shift 2
chunk=5; out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
last=$((first + games - 1))
for ((s = first; s <= last; s += chunk)); do
  n=$chunk; ((s + n - 1 > last)) && n=$((last - s + 1))
  echo "$n $s"
done | xargs -P "${JOBS:-$(nproc)}" -L1 bash -c \
  'o=$1; shift; n=${@: -2:1}; s=${@: -1}; set -- "${@:1:$#-2}"; luajit tests/sim.lua "$n" 8000 "$s" --quiet "$@" > "$o/$s" 2>&1 || echo "$s" >> "$o/failed"' \
  _ "$out" "$@"
if [ -s "$out/failed" ]; then
  for s in $(cat "$out/failed"); do cat "$out/$s"; done
  echo "FAILED: a seed crashed (above)"; exit 1
fi
cat "$out"/* | awk -v opts="$*" '
  /^reached floor 10/ { split($4, a, "/"); hit += a[1]; n += a[2] }
  /^died/             { split($2, a, "/"); died += a[1] }
  /deaths by floor/   { sub(/.*floor: /, ""); m = split($0, f, " "); for (i = 1; i <= m; i++) if (split(f[i], a, ":") == 2) by[a[1]] += a[2] }
  END {
    printf "reached floor 10: %d/%d = %.1f%% (+/- %.1f)  died %d ", hit, n, 100 * hit / n, 100 * sqrt(hit / n * (1 - hit / n) / n), died
    printf " by floor:"; for (i = 1; i < 40; i++) if (by[i]) printf " %d:%d", i, by[i]
    printf "  [%s]\n", opts }'
