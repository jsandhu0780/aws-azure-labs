#!/usr/bin/env bash
# Record the AWS console and Azure portal as 1080p clips.
#   ./scripts/console.sh login                  one-time: sign in to both portals in the recording browser
#   ./scripts/console.sh build replicate ...    record stages: build replicate protect attack recover cost ep00
# Uses your installed Google Chrome with its own profile in .console-profile/ (kept out of git).
source "$(dirname "$0")/lib.sh"
need node; need npm; need ffmpeg
[[ $# -ge 1 ]] || { sed -n '2,5p' "$0"; exit 1; }

DIR="$ROOT/scripts/console"
[[ -d "$DIR/node_modules/playwright" ]] || (cd "$DIR" && npm install --silent --no-audit --no-fund)
# Playwright records video with its own ffmpeg build (separate from Homebrew ffmpeg).
compgen -G "$HOME/Library/Caches/ms-playwright/ffmpeg-*" >/dev/null || (cd "$DIR" && npx --yes playwright install ffmpeg)

export CONSOLE_PROFILE="$ROOT/.console-profile" CONSOLE_OUT="$REC/console" DEMO_FILE="customer-records.txt"
mkdir -p "$CONSOLE_OUT"

if [[ "$1" != login ]]; then
  [[ -d "$CONSOLE_PROFILE" ]] || { echo "Run './scripts/console.sh login' first."; exit 1; }
  azure_login_check
  export AZ_SUB="$ARM_SUBSCRIPTION_ID"
  AZ_TENANT=$(az account show --query tenantId -o tsv); export AZ_TENANT
  # Resource names: live from Terraform, or saved by film.sh (needed for 'cost' after teardown).
  if tf_init aws 2>/dev/null && AWS_P=$(out aws primary_bucket 2>/dev/null); then
    AWS_R=$(out aws replica_bucket); tf_init azure
    AZ_RG=$(out azure resource_group); AZ_P=$(out azure primary_account)
    AZ_R=$(out azure replica_account); CT=$(out azure container)
    export AWS_P AWS_R AZ_RG AZ_P AZ_R CT
  elif [[ -f "$ROOT/.film.$ENV" ]]; then
    # shellcheck disable=SC1090
    source "$ROOT/.film.$ENV"; export AWS_P AWS_R AZ_RG AZ_P AZ_R CT
  fi
fi

node "$DIR/shots.mjs" "$@"

# Playwright writes WebM; convert to H.264 MP4 for the editor.
shopt -s nullglob
for f in "$CONSOLE_OUT"/*.webm; do
  ffmpeg -y -loglevel error -i "$f" -c:v libx264 -preset veryfast -crf 18 -pix_fmt yuv420p \
    -movflags faststart "${f%.webm}.mp4" && rm -f "$f" && echo "==> recordings/console/$(basename "${f%.webm}").mp4"
done
