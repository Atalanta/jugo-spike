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
PYTHONPATH="$here" nix shell --impure --expr "$python" -c python3 "$here/synthesize.py" "$work"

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

mkdir -p ft8sim
for snr in -20 -18 -16 -14 -12 -8 -4 0 4; do
  directory=$(mktemp -d)
  (cd "$directory" && nix shell nixpkgs#wsjtx -c ft8sim "CQ 2E0IHM IO90" 1500.0 0.0 0.0 0.0 5 "$snr" > /dev/null)
  for file in "$directory"/*.wav; do
    mv "$file" "ft8sim/$(printf 's%+03d' "$snr")_$(basename "$file")"
  done
  rm -rf "$directory"
done
ls "$work"/ft8sim/*.wav > ft8sim.txt

grep -E 's-(1[6-9]|2[0-2])_' thresh.txt > thresh_near.txt
cat real.txt synth.txt thresh_near.txt inter.txt inject.txt ft8sim.txt > jt9.txt
probe inject.txt decode inject.tsv
probe ft8sim.txt decode ft8sim.tsv

rm -rf jparts
mkdir jparts
index=0
while read -r wav; do
  index=$((index + 1))
  echo "$wav jparts/$index.tsv"
done < jt9.txt | nix shell nixpkgs#wsjtx -c xargs -P "$jobs" -L1 "$here/jt9.sh"
cat $(ls jparts/*.tsv | sort -V) > jt9.tsv

PYTHONPATH="$here" nix shell --impure --expr "$python" -c python3 "$here/report.py" | tee report.txt
echo "results in $work"
