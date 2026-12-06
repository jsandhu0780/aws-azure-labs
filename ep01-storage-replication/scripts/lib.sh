#!/usr/bin/env bash
# Shared helpers. ENV=dev (default) or ENV=prod.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV="${ENV:-dev}"
[[ "$ENV" =~ ^(dev|prod)$ ]] || { echo "ENV must be dev or prod"; exit 1; }

need() { command -v "$1" >/dev/null || { echo "Missing tool: $1"; exit 1; }; }

tf() { # tf <aws|azure> <terraform args...>
  local cloud="$1"; shift
  terraform -chdir="$ROOT/live/$cloud" "$@"
}

tf_init() { # one state per environment via workspaces
  local cloud="$1"
  tf "$cloud" init -input=false -upgrade >/dev/null
  tf "$cloud" workspace select -or-create "$ENV" >/dev/null
}

out() { tf "$1" output -raw "$2"; }

azure_login_check() {
  az account show >/dev/null 2>&1 || { echo "Run 'az login' first"; exit 1; }
  export ARM_SUBSCRIPTION_ID="${ARM_SUBSCRIPTION_ID:-$(az account show --query id -o tsv)}"
}

aws_login_check() {
  aws sts get-caller-identity >/dev/null 2>&1 || { echo "Run 'aws configure' or 'aws sso login' first"; exit 1; }
}

my_ip() { curl -fsS https://api.ipify.org; }

# ---- Recording helpers (film.sh, record.sh, cost.sh) ----
REC="$ROOT/recordings"

rec_term() { # rec_term <name> <command...>: record a terminal clip to recordings/<name>.mp4
  local name="$1"; shift
  mkdir -p "$REC"
  COLUMNS=110 LINES=32 asciinema rec --overwrite -c "$*" "$REC/$name.cast"
  cast_to_mp4 "$name"
}

cast_to_mp4() { # long silent waits are squeezed to 2s; the edit sets the final pace
  local name="$1"
  agg --font-size 22 --theme monokai --idle-time-limit 2 "$REC/$name.cast" "$REC/$name.gif"
  ffmpeg -y -loglevel error -i "$REC/$name.gif" -movflags faststart -pix_fmt yuv420p \
    -vf "scale=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -preset veryfast -crf 18 "$REC/$name.mp4"
  rm -f "$REC/$name.gif"
  echo "==> recordings/$name.mp4"
}

console_shots() { # console_shots <stage...>: record the AWS console + Azure portal for each stage
  "$ROOT/scripts/console.sh" "$@" || echo "  (console shots had a problem; terminal clips are unaffected)"
}
