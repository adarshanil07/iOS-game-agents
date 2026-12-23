#!/bin/sh
# T-140: WAV (from gen_audio.py) to CAF IMA4 mono 44.1 kHz. Own work, CC0. Needs macOS afconvert.
# Usage: sh convert.sh <wav_dir> <out_dir>
set -eu
for f in "$1"/wz_*.wav; do
  afconvert -f caff -d ima4 -c 1 -r 44100 "$f" "$2/$(basename "${f%.wav}").caf"
done
