#!/usr/bin/env bash
# generate.sh — regenerate the flex "ruleset" test scanners (run under MSYS2, or any Linux).
#
# Upstream flex builds most of its tests from small *.rules files: testmaker.sh
# wraps each one in a per-back-end main() with m4 (testmaker.m4), giving one
# scanner per back end (nr, r, c99), plus a tableopts scanner for every table
# option. Upstream does this at `make check` time; we do it once here and
# commit the output to ruleset/, so the Windows CTest gate needs no m4 or sh.
#
# The *.rules, testmaker.sh and testmaker.m4 in cases/ are verbatim copies of
# upstream/flex/tests. The test list matches upstream's ruleset.sh. Re-run this
# after refreshing them from a new flex release.
#
#   Usage (from MSYS2): tests/flex/generate.sh
set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
CASES="$HERE/cases"
OUT="$HERE/ruleset"

command -v m4 >/dev/null || { echo "generate.sh: needs m4 (pacman -S m4)" >&2; exit 1; }

rm -rf "$OUT"
mkdir -p "$OUT"
cd "$OUT"

make_one() {
    sh "$CASES/testmaker.sh" -i "$CASES" "$1"
}

# Same back ends and exclusions as upstream's `ruleset.sh nr r c99`.
n=0
for backend in nr r c99; do
    for rules in "$CASES"/*.rules; do
        stem=$(basename "$rules" .rules)
        if [ "$backend" != nr ]; then
            case "$stem" in lexcompat|posixlycorrect) continue ;; esac
        fi
        make_one "${stem}_${backend}.l"
        n=$((n+1))
    done
    for kind in opt ser ver; do
        for opt in Ca Ce Cf CxF Cm Cem Cae Caef CaexF Cam Caem; do
            make_one "tableopts_${kind}_${backend}-${opt}.${kind}.l"
            n=$((n+1))
        done
    done
done

echo "generate.sh: wrote $n scanners to $OUT"
