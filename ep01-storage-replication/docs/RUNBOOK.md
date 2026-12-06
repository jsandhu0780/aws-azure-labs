# Runbook — Episode 1 storage & replication

Every alert email links here. Find the alert name, follow the steps, write down what happened.

## Alert: `*-replication-latency` (AWS)
Objects are taking longer than 15 minutes to reach the replica.
1. Check the AWS Health Dashboard for S3 issues in ca-central-1 / ca-west-1.
2. CloudWatch → S3 → Replication metrics: is `OperationsPendingReplication` growing?
3. A large upload burst can cause temporary lag. If pending is shrinking, wait and watch.
4. If it keeps growing for 1 hour, open an AWS support case (RTC has an SLA; you may be owed credits).

## Alert: `*-replication-failed` (AWS)
1. Check the replication role still exists and has the policy (someone may have edited IAM).
   `terraform -chdir=live/aws plan -var-file=env/<env>.tfvars` will show drift.
2. Check both KMS keys are **Enabled** (not disabled or pending deletion).
3. Find failed objects: S3 console → bucket → Metrics → Replication, or enable S3 Inventory with
   replication status. Re-copy a failed object onto itself to retrigger:
   `aws s3 cp s3://BUCKET/KEY s3://BUCKET/KEY --metadata-directive REPLACE`
4. Run `./scripts/verify.sh`.

## Alert: `*-availability` (Azure)
1. Check Azure Service Health for Storage in the account's region.
2. If the primary region is down, read from the replica (Canada East). Data written in the last
   few minutes may not have replicated yet. Note this in the incident record.

## Alert: `*-tamper-*` (Azure)
Someone deleted, or tried to delete, a storage account, the replication policy or the Key Vault.
1. Treat it as a security incident until proven otherwise.
2. Log Analytics → `AzureActivity | where OperationNameValue endswith "DELETE"`: who, from where.
3. If unexpected: revoke that identity's sessions in Entra ID and rotate credentials.
4. The replica's immutable versions survive. Re-apply Terraform to recreate deleted resources.
5. Key Vault: it's soft-deleted with purge protection, so recover it with `az keyvault recover --name <vault>`.

## Restore procedures
**Restore a deleted file (primary still exists)**
- AWS: delete the delete-marker version. `demo.sh` scene 8 shows the exact command.
- Azure: download the previous version and upload it again (scene 8), or undelete within 14 days if soft-deleted.

**Restore from the replica (primary region lost or data corrupted)**
- AWS: `aws s3 sync s3://<replica> s3://<new-primary> --source-region ca-west-1`
- Azure: `azcopy copy "https://<replica>.blob.core.windows.net/data/*" "https://<new>.blob.core.windows.net/data/" --recursive`
  (log in with `azcopy login`; shared keys are disabled).
- Point applications to the replica directly if speed matters more than tidiness.

**Quarterly test (put it on the calendar)**
Run `ENV=dev ./scripts/up.sh && ./scripts/demo.sh && ./scripts/down.sh` and file the output.
A backup you haven't restored from is a guess.

## Deploying from CI without secrets
- AWS: create an IAM role trusting `token.actions.githubusercontent.com` scoped to your repo and branch,
  then use `aws-actions/configure-aws-credentials` with `role-to-assume`.
- Azure: create an app registration with a federated credential for the repo,
  then use `azure/login` with `client-id`, `tenant-id`, `subscription-id`. No client secret.
- Require a manual approval (GitHub Environments) on the `prod` deploy job.
