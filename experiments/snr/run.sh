#!/bin/sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
work=${1:-$(mktemp -d)}
: "${JUGO_FT8_TEST_WAVS:?run inside nix develop}"
source_root=$(cd "$JUGO_FT8_TEST_WAVS/../.." && pwd)
jobs=$(nproc)
python='let p = (builtins.getFlake "nixpkgs").legacyPackages.${builtins.currentSystem}; in p.python3.withPackages (ps: [ps.matplotlib ps.numpy])'

mkdir -p "$work/parts"
cd "$root"
ruby -I lib "$here/signals.rb" "$work"

nix shell nixpkgs#gcc -c gcc -O2 -w -I"$source_root" -o "$work/probe" "$here/probe.c" \
  "$source_root"/ft8/*.c "$source_root"/common/*.c "$source_root"/fft/*.c -lm

cd "$work"
nix shell --impure --expr "$python" -c python3 "$here/synthesize.py" "$work"

ls "$JUGO_FT8_TEST_WAVS"/*.wav "$JUGO_FT8_TEST_WAVS"/*/*.wav | while read -r wav; do
  [ -f "${wav%.wav}.txt" ] && echo "$wav"
done > real.txt

probe() {
  rm -f parts/*.tsv
  index=0
  while read -r wav; do
    index=$((index + 1))
    echo "$wav parts/$index.tsv $2"
  done < "$1" | xargs -P "$jobs" -L1 sh -c './probe $0 $2 2>/dev/null | grep -P "\t" > $1 || true'
  cat $(ls parts/*.tsv | sort -V) > "$3"
}

probe real.txt decode probe.tsv
probe synth.txt decode synth.tsv
probe thresh.txt decode thresh.tsv
probe randsyn.txt decode randsyn.tsv
probe inter.txt decode inter.tsv
probe noise.txt noise noise.tsv

PYTHONPATH="$here" nix shell --impure --expr "$python" -c python3 "$here/report.py" | tee report.txt
echo "results in $work"
