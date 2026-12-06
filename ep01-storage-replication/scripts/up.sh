#!/usr/bin/env bash
# Build both clouds. Usage: ENV=dev ./scripts/up.sh
source "$(dirname "$0")/lib.sh"
need terraform; need aws; need az; need curl
aws_login_check; azure_login_check

IP="$(my_ip)"
echo "==> Environment: $ENV | your public IP (allowed through Azure firewalls): $IP"
date +%s > "$ROOT/.started_at.$ENV"

echo "==> AWS: ca-central-1 -> ca-west-1"
tf_init aws
tf aws apply -input=false -var-file="env/$ENV.tfvars" ${AUTO_APPROVE:+-auto-approve}

echo "==> Azure: Canada Central -> Canada East"
tf_init azure
tf azure apply -input=false -var-file="env/$ENV.tfvars" -var="allowed_ips=[\"$IP\"]" ${AUTO_APPROVE:+-auto-approve}

cat <<MSG
==> Both clouds are up.
    1. Confirm the AWS SNS subscription email so alarms reach you.
    2. Azure RBAC can take ~5 min to apply to blob data. Then run:
       ./scripts/verify.sh   (health check)
       ./scripts/demo.sh     (or ./scripts/record.sh to film it)
MSG
