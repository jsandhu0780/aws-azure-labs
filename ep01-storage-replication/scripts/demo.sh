#!/usr/bin/env bash
# On-camera demo (dev only): upload -> replicate -> accidental delete -> replica
# survives -> attacker can't wipe the replica -> recover primary.
# PAUSE=0 ./scripts/demo.sh runs without pauses.
source "$(dirname "$0")/lib.sh"
[[ "$ENV" == dev ]] || { echo "The demo deletes data. Run it in dev only."; exit 1; }
aws_login_check; azure_login_check

PAUSE="${PAUSE:-3}"
FILE="customer-records.txt"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT  # cd into it after reading outputs: short paths on camera

scene() { printf '\n\033[1;36m=== %s ===\033[0m\n' "$*"; sleep "$PAUSE"; }
run()   { # show the real command (not our helper names) so viewers can copy it
  local shown="$*"
  shown="${shown/#s3p /aws --region ca-central-1 }"
  shown="${shown/#s3r /aws --region ca-west-1 }"
  shown="${shown/#azb /az storage blob }"
  printf '\033[2m$ %s\033[0m\n' "$shown"; eval "$*"; }
ok()    { printf '\033[1;32m  %s\033[0m\n' "$*"; }
bad()   { printf '\033[1;31m  %s\033[0m\n' "$*"; }

AWS_P=$(out aws primary_bucket); AWS_R=$(out aws replica_bucket)
AZ_P=$(out azure primary_account); AZ_R=$(out azure replica_account); CT=$(out azure container)
azb() { az storage blob "$@" --auth-mode login --only-show-errors; }
s3p() { aws "$@" --region ca-central-1; }
s3r() { aws "$@" --region ca-west-1; }
cd "$WORK"

scene "1. Create an important file"
echo "Sky Technologies customer records — $(date -u +%FT%TZ)" > "$FILE"
run cat "$FILE"

scene "2. Upload to the primary region on both clouds (encrypted with our own keys)"
run s3p s3 cp "$FILE" "s3://$AWS_P/$FILE"
run azb upload --account-name "$AZ_P" -c "$CT" -n "$FILE" -f "$FILE" --overwrite --no-progress -o none

scene "3. Wait for replication to the second region"
start=$(date +%s); aws_done=""; az_done=""
while [[ -z "$aws_done" || -z "$az_done" ]]; do
  now=$(( $(date +%s) - start ))
  if [[ -z "$aws_done" ]] && s3r s3api head-object --bucket "$AWS_R" --key "$FILE" >/dev/null 2>&1; then
    aws_done=$now; ok "AWS   replica has it after ${now}s (Calgary)"
  fi
  if [[ -z "$az_done" ]] && [[ $(azb exists --account-name "$AZ_R" -c "$CT" -n "$FILE" --query exists -o tsv 2>/dev/null) == "true" ]]; then
    az_done=$now; ok "Azure replica has it after ${now}s (Quebec)"
  fi
  if (( now > 1200 )); then bad "Timed out after 20 min. Run ./scripts/verify.sh"; exit 1; fi
  sleep 5
done

scene "4. Disaster: someone deletes the file from the primary"
run s3p s3 rm "s3://$AWS_P/$FILE"
run azb delete --account-name "$AZ_P" -c "$CT" -n "$FILE"

scene "5. Primary is empty..."
run "s3p s3 ls s3://$AWS_P/ || true"
run azb list --account-name "$AZ_P" -c "$CT" --query "[].name" -o tsv

scene "6. ...but the replicas still have it"
run s3r s3 ls "s3://$AWS_R/"
run azb list --account-name "$AZ_R" -c "$CT" --query "[].name" -o tsv

scene "7. Ransomware: the attacker tries to wipe the backup too"
VID=$(s3r s3api list-object-versions --bucket "$AWS_R" --prefix "$FILE" --query 'Versions[0].VersionId' --output text)
if s3r s3api delete-object --bucket "$AWS_R" --key "$FILE" --version-id "$VID" 2>"$WORK/err"; then
  bad "AWS deleted it (Object Lock is NOT working)"
else
  ok "AWS blocked it: $(tr -d '\n' < "$WORK/err" | sed -n 's/.*operation: //p' | head -1)"
fi
if azb delete --account-name "$AZ_R" -c "$CT" -n "$FILE" 2>"$WORK/err"; then
  bad "Azure deleted it (immutability is NOT working)"
else
  ok "Azure blocked it: $(grep -o 'BlobImmutableDueToPolicy\|This operation is not permitted[^.]*' "$WORK/err" | head -1)"
fi

scene "8. Recover the primary from version history"
MARKER=$(s3p s3api list-object-versions --bucket "$AWS_P" --prefix "$FILE" \
  --query 'DeleteMarkers[?IsLatest].VersionId | [0]' --output text)
run s3p s3api delete-object --bucket "$AWS_P" --key "$FILE" --version-id "$MARKER" ">/dev/null"
VER=$(azb list --account-name "$AZ_P" -c "$CT" --include v --prefix "$FILE" \
  --query "sort_by([?name=='$FILE'], &versionId)[-1].versionId" -o tsv)
run azb download --account-name "$AZ_P" -c "$CT" -n "$FILE" --version-id "$VER" -f restored.txt --no-progress -o none
run azb upload --account-name "$AZ_P" -c "$CT" -n "$FILE" -f restored.txt --overwrite --no-progress -o none

scene "9. Back on both clouds"
run s3p s3 ls "s3://$AWS_P/"
run azb list --account-name "$AZ_P" -c "$CT" --query "[].name" -o tsv

scene "Done. Replication: AWS ${aws_done}s, Azure ${az_done}s. Teardown: ./scripts/down.sh"
