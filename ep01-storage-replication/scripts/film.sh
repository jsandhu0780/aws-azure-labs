#!/usr/bin/env bash
# Film Episode 1 hands-free (dev only): build -> verify -> demo -> console proof shots -> teardown.
#   ./scripts/film.sh              everything; leaves the lab running (Azure's 1-day WORM lock
#                                  can't be removed the same day on a new account). Next day:
#                                  ./scripts/cost.sh, then ./scripts/down.sh
#   TEARDOWN=1 ./scripts/film.sh   also try to tear down at the end (AWS always works; Azure may need a rerun tomorrow)
#   SKIP_CONSOLE=1 ./scripts/film.sh   terminal clips only
# One-time before the first run:  brew install asciinema agg ffmpeg node  and  ./scripts/console.sh login
# Next day: ./scripts/cost.sh for the cost reveal.
source "$(dirname "$0")/lib.sh"
[[ "$ENV" == dev ]] || { echo "Filming runs in dev only (the demo deletes data)."; exit 1; }
for t in terraform aws az jq curl asciinema agg ffmpeg; do need "$t"; done
if [[ -z "${SKIP_CONSOLE:-}" && ! -d "$ROOT/.console-profile" ]]; then
  echo "Run ./scripts/console.sh login first (or SKIP_CONSOLE=1 for terminal clips only)."; exit 1
fi
aws_login_check; azure_login_check
if [[ -z "${SKIP_CONSOLE:-}" ]]; then # fail now, not halfway through an unattended run
  "$ROOT/scripts/console.sh" check || { echo "Console sign-in expired. Run ./scripts/console.sh login, then film.sh again."; exit 1; }
fi
command -v caffeinate >/dev/null && { caffeinate -dims -w $$ & } # keep the Mac awake
mkdir -p "$REC"; t0=$(date +%s)
banner() { printf '\n\033[1;35m##### %s #####\033[0m\n' "$*"; }

banner "1/6 Build both clouds"
rec_term 01-up "env AUTO_APPROVE=1 $ROOT/scripts/up.sh"
tf_init aws; tf_init azure
AWS_P=$(out aws primary_bucket 2>/dev/null) || { echo "Build failed: see recordings/01-up.cast or rerun ./scripts/up.sh"; exit 1; }
AWS_R=$(out aws replica_bucket); AZ_RG=$(out azure resource_group)
AZ_P=$(out azure primary_account); AZ_R=$(out azure replica_account); CT=$(out azure container)
cat > "$ROOT/.film.$ENV" <<VARS
FILM_DATE=$(date -u +%F)
AWS_P=$AWS_P
AWS_R=$AWS_R
AZ_RG=$AZ_RG
AZ_P=$AZ_P
AZ_R=$AZ_R
CT=$CT
VARS

banner "2/6 Waiting for every protection + Azure data access (up to 15 min)"
echo "    Meanwhile: confirm the AWS SNS subscription email."
ready=""
for _ in $(seq 1 30); do
  if "$ROOT/scripts/verify.sh" >/dev/null 2>&1 &&
     az storage blob list --account-name "$AZ_P" -c "$CT" --auth-mode login --only-show-errors -o none 2>/dev/null; then
    ready=1; break
  fi
  sleep 30
done
[[ -n "$ready" ]] || { echo "Not ready after 15 min. Run ./scripts/verify.sh to see what failed; nothing was torn down."; exit 1; }

banner "3/6 Health check"
rec_term 02-verify "$ROOT/scripts/verify.sh"
[[ -n "${SKIP_CONSOLE:-}" ]] || console_shots build

banner "4/6 The demo (9 scenes)"
rec_term 03-demo "env PAUSE=${PAUSE:-3} $ROOT/scripts/demo.sh"

banner "5/6 Console proof shots"
[[ -n "${SKIP_CONSOLE:-}" ]] || console_shots replicate protect attack recover

banner "6/6 Teardown"
if [[ -z "${TEARDOWN:-}" ]]; then
  echo "Leaving the lab running (a few cents a day). Re-record any clip now if needed."
  echo "Tomorrow: ./scripts/cost.sh, then AUTO_APPROVE=1 ./scripts/down.sh"
else
  rec_term 04-down "env AUTO_APPROVE=1 $ROOT/scripts/down.sh" || true
  echo "LIVE_MIN=$(( ($(date +%s) - t0) / 60 ))" >> "$ROOT/.film.$ENV"
  tf_init azure; [[ -z "$(tf azure state list 2>/dev/null)" ]] || echo "Azure isn't fully gone (1-day immutability in dev). Run ./scripts/down.sh again tomorrow."
fi

banner "Done in $(( ($(date +%s) - t0) / 60 )) min"
find "$REC" -name '*.mp4' | sort | sed "s|$ROOT/||; s|^|  |"
echo "Tomorrow: ./scripts/cost.sh for the cost reveal."
