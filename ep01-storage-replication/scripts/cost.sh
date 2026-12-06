#!/usr/bin/env bash
# Next-day cost reveal: what this episode really cost on both clouds, as an on-camera terminal scene.
#   ./scripts/cost.sh              records recordings/cost.mp4 plus console cost clips
#   NO_RECORD=1 ./scripts/cost.sh  just prints
# Range: filming day (saved by film.sh) to today. Override: FROM=YYYY-MM-DD TO=YYYY-MM-DD.
# Billing data lags: AWS ~24h, Azure 8-24h. Each AWS Cost Explorer API call costs US$0.01.
source "$(dirname "$0")/lib.sh"
need jq; aws_login_check; azure_login_check

if [[ "${1:-}" != --print && -z "${NO_RECORD:-}" ]]; then
  need asciinema; need agg; need ffmpeg
  rec_term cost "$ROOT/scripts/cost.sh --print"
  [[ -n "${SKIP_CONSOLE:-}" ]] || console_shots cost
  exit 0
fi

# shellcheck disable=SC1090
[[ -f "$ROOT/.film.$ENV" ]] && source "$ROOT/.film.$ENV"
day() { date -u -v"$1"d +%F 2>/dev/null || date -u -d "$1 day" +%F; } # macOS, then GNU
FROM="${FROM:-${FILM_DATE:-$(day -1)}}"
TO="${TO:-$(day +1)}" # exclusive end
TAG='skytech-ep01'

say()  { printf '%b\n' "$*"; sleep "${BEAT:-0.6}"; }
line() { printf '  %-42s %10s\n' "$1" "$2"; sleep 0.25; }
money() { awk -v v="$1" -v c="$2" 'BEGIN{ if (v>0 && v<0.005) printf "<0.01 %s", c; else printf "%.2f %s", v, c }'; }

# ---- AWS (pay-as-you-go usage, before free-tier credits) ----
aws_query() {
  aws ce get-cost-and-usage --region us-east-1 --time-period "Start=$FROM,End=$TO" \
    --granularity MONTHLY --metrics UnblendedCost --group-by Type=DIMENSION,Key=SERVICE --filter "$1" --output json |
  jq '[.ResultsByTime[].Groups[] | {s: .Keys[0], c: (.Metrics.UnblendedCost.Amount | tonumber)}]
      | group_by(.s) | map({s: .[0].s, c: (map(.c) | add)}) | map(select(.c > 0)) | sort_by(-.c)'
}
USAGE='{"Dimensions":{"Key":"RECORD_TYPE","Values":["Usage"]}}'
AWS_NOTE="tag project=$TAG"
AWS_ROWS=$(aws_query "{\"And\":[{\"Tags\":{\"Key\":\"project\",\"Values\":[\"$TAG\"]}},$USAGE]}")
if [[ $(jq length <<<"$AWS_ROWS") -eq 0 ]]; then # cost tag not activated yet: fall back to the whole account
  AWS_ROWS=$(aws_query "$USAGE"); AWS_NOTE="whole account (activate the 'project' cost tag for a tag filter)"
fi

# ---- Azure (actual cost, billing currency) ----
az_query() { # $1 = filter JSON
  local body
  body=$(jq -n --arg f "${FROM}T00:00:00Z" --arg t "${TO}T00:00:00Z" --argjson filter "$1" '{
    type: "ActualCost", timeframe: "Custom", timePeriod: {from: $f, to: $t},
    dataset: {granularity: "None", aggregation: {c: {name: "Cost", function: "Sum"}},
              grouping: [{type: "Dimension", name: "ServiceName"}], filter: $filter}}')
  az rest --method post --body "$body" \
    --url "https://management.azure.com/subscriptions/$ARM_SUBSCRIPTION_ID/providers/Microsoft.CostManagement/query?api-version=2023-03-01" |
  jq '.properties as $p | ($p.columns | map(.name)) as $n
      | $p.rows | map({c: .[$n | index("Cost")], s: .[$n | index("ServiceName")], cur: .[$n | index("Currency")]})
      | map(select(.c > 0)) | sort_by(-.c)'
}
AZ_NOTE="tag project=$TAG"
AZ_ROWS=$(az_query "{\"tags\":{\"name\":\"project\",\"operator\":\"In\",\"values\":[\"$TAG\"]}}")
if [[ $(jq length <<<"$AZ_ROWS") -eq 0 && -n "${AZ_RG:-}" ]]; then
  AZ_ROWS=$(az_query "{\"dimensions\":{\"name\":\"ResourceGroupName\",\"operator\":\"In\",\"values\":[\"$AZ_RG\"]}}")
  AZ_NOTE="resource group $AZ_RG"
fi

# ---- the scene ----
clear 2>/dev/null || true
say "\033[1;36m=== What this episode really cost ===\033[0m"
say "\033[2m$FROM to $(day +0) | ${LIVE_MIN:+environment live ~$LIVE_MIN min | }list prices, before free credits\033[0m\n"

say "\033[1;33mAWS\033[0m \033[2m($AWS_NOTE)\033[0m"
while IFS=$'\t' read -r s c; do line "$s" "$(money "$c" USD)"; done < <(jq -r '.[] | [.s, .c] | @tsv' <<<"$AWS_ROWS")
AWS_T=$(jq '[.[].c] | add // 0' <<<"$AWS_ROWS")
say "  \033[1m$(printf '%-42s %10s' 'Total' "$(money "$AWS_T" USD)")\033[0m\n"

AZ_CUR=$(jq -r '.[0].cur // "CAD"' <<<"$AZ_ROWS")
say "\033[1;34mAzure\033[0m \033[2m($AZ_NOTE)\033[0m"
while IFS=$'\t' read -r s c; do line "$s" "$(money "$c" "$AZ_CUR")"; done < <(jq -r '.[] | [.s, .c] | @tsv' <<<"$AZ_ROWS")
AZ_T=$(jq '[.[].c] | add // 0' <<<"$AZ_ROWS")
say "  \033[1m$(printf '%-42s %10s' 'Total' "$(money "$AZ_T" "$AZ_CUR")")\033[0m\n"

if [[ $(jq length <<<"$AWS_ROWS") -eq 0 || $(jq length <<<"$AZ_ROWS") -eq 0 ]]; then
  say "\033[2mA total of 0 usually means billing data hasn't landed yet. Try again in a few hours.\033[0m"
fi
