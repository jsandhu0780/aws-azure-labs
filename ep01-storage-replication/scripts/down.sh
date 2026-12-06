#!/usr/bin/env bash
# Tear down an environment. dev: fully automatic. prod: asks you to type the name.
source "$(dirname "$0")/lib.sh"
need jq; aws_login_check; azure_login_check

if [[ "$ENV" == prod ]]; then
  read -rp "This destroys PRODUCTION backups. Type 'destroy prod' to continue: " a
  [[ "$a" == "destroy prod" ]] || { echo "Cancelled."; exit 1; }
fi

tf_init aws; tf_init azure

if [[ "$ENV" == dev ]]; then
  echo "==> AWS: removing GOVERNANCE-locked versions from the replica"
  AWS_R=$(out aws replica_bucket 2>/dev/null || true)   # empty on a rerun after AWS is already destroyed
  while [[ -n "$AWS_R" ]]; do
    # shellcheck disable=SC2016  # backticks are a JMESPath literal
    batch=$(aws s3api list-object-versions --bucket "$AWS_R" --region ca-west-1 --max-items 500 --output json \
      --query '{Objects: [Versions, DeleteMarkers][][].{Key:Key,VersionId:VersionId}, Quiet: `true`}')
    [[ $(jq '.Objects | length' <<<"$batch") -eq 0 ]] && break
    aws s3api delete-objects --bucket "$AWS_R" --region ca-west-1 --bypass-governance-retention --delete "$batch" >/dev/null
  done

  echo "==> Azure: unlocking and deleting the replica's WORM-protected blob versions"
  AZ_R=$(out azure replica_account 2>/dev/null || true); CT=$(out azure container 2>/dev/null || true); CT="${CT:-data}"
  # A partial destroy can drop the Terraform outputs: find the replica (Canada East) in the resource group instead.
  [[ -z "$AZ_R" ]] && AZ_R=$(az storage account list -g "rg-skytechep01$ENV" \
    --query "[?primaryLocation=='canadaeast'].name | [0]" -o tsv 2>/dev/null || true)
  echo "  replica account: ${AZ_R:-none left}"
  # Destroy may already have removed our data roles on a rerun: re-grant (idempotent), then retry while RBAC propagates.
  me=$(az ad signed-in-user show --query id -o tsv)
  scope=""; [[ -n "$AZ_R" ]] && scope=$(az storage account show -n "$AZ_R" --query id -o tsv 2>/dev/null || true)
  [[ -n "$scope" ]] && az role assignment create --assignee-object-id "$me" --assignee-principal-type User \
    --role "Storage Blob Data Owner" --scope "$scope" -o none --only-show-errors || true
  azr() { az storage blob "$@" --account-name "$AZ_R" -c "$CT" --auth-mode login --only-show-errors; }
  unlock() { az rest --method delete --resource "https://storage.azure.com" \
    --url "https://$AZ_R.blob.core.windows.net/$CT/$1?versionid=$2&comp=immutabilityPolicies" \
    --headers "x-ms-version=2023-11-03" >/dev/null 2>"$ROOT/.azunlock.err"; }
  for attempt in $(seq 1 "${AZ_ATTEMPTS:-40}"); do   # a new role can take 10-20 min to reach the data plane
    [[ -z "$scope" ]] && break   # account already gone
    if ! list=$(azr list --include v --query "[].[name, versionId]" -o tsv 2>"$ROOT/.azlist.err"); then
      echo "  waiting for blob data permissions ($attempt/40): $(head -c 90 "$ROOT/.azlist.err" | tr -d '\n')"; sleep 30; continue
    fi
    [[ -z "$list" ]] && { echo "  replica container is empty"; break; }
    while IFS=$'\t' read -r name ver; do unlock "$name" "$ver" || echo "  could not unlock $name@$ver: $(grep -o 'ErrorCode[^<]*\|<Code>[^<]*\|"code": *"[^"]*"\|ERROR: .\{0,80\}' "$ROOT/.azunlock.err" | head -1)"; done <<<"$list"
    cut -f1 <<<"$list" | sort -u | while read -r name; do azr delete -n "$name" >/dev/null 2>&1 || true; done
    # az storage blob delete has no --version-id: delete each version through the REST API
    while IFS=$'\t' read -r name ver; do
      az rest --method delete --resource "https://storage.azure.com" --headers "x-ms-version=2023-11-03" \
        --url "https://$AZ_R.blob.core.windows.net/$CT/$name?versionid=$ver" >/dev/null 2>"$ROOT/.azdel.err" \
        || echo "  could not delete $name@$ver: $(grep -o '<Code>[^<]*\|"code": *"[^"]*"\|ERROR: .\{0,80\}' "$ROOT/.azdel.err" | head -1)"
    done <<<"$list"
    sleep 5
  done
fi

IP="$(my_ip)"
echo "==> Destroying AWS ($ENV)"
tf aws destroy -input=false -var-file="env/$ENV.tfvars" ${AUTO_APPROVE:+-auto-approve}
echo "==> Destroying Azure ($ENV)"
tf azure destroy -input=false -var-file="env/$ENV.tfvars" -var="allowed_ips=[\"$IP\"]" ${AUTO_APPROVE:+-auto-approve} || {
  echo "Azure destroy failed. If it's an immutability error, retention is 1 day in dev: rerun tomorrow."; exit 1; }

if [[ -f "$ROOT/.started_at.$ENV" ]]; then
  echo "==> Environment was live for ~$(( ( $(date +%s) - $(cat "$ROOT/.started_at.$ENV") ) / 60 )) min."
  rm -f "$ROOT/.started_at.$ENV"
fi
echo "==> Real cost appears in ~24h: AWS Cost Explorer and Azure Cost Management, filter tag project=skytech-ep01."
echo "    Note: KMS keys and the Key Vault stay in 'pending deletion' for their safety window (no data, minimal cost)."
