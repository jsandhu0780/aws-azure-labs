#!/usr/bin/env bash
# Record only the 9-scene demo as a terminal video (film.sh records everything).
source "$(dirname "$0")/lib.sh"
need asciinema; need agg; need ffmpeg
rec_term demo "$ROOT/scripts/demo.sh"
