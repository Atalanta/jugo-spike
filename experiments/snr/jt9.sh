#!/bin/sh
set -eu

export OMP_NUM_THREADS=1
wav=$(realpath "$1")
out=$(realpath -m "$2")
directory=$(mktemp -d)
trap 'rm -rf "$directory"' EXIT

cd "$directory"
jt9 -8 -d 3 "$wav" 2>/dev/null | grep -P '^\d{6}\s' | while read -r line; do
  printf '%s\t%s\n' "$wav" "$line"
done > "$out" || true
