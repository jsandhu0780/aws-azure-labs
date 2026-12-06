#!/usr/bin/env bash
# Production health check: is every protection actually on? Exit 1 on any failure.
source "$(dirname "$0")/lib.sh"
aws_login_check; azure_login_check
fail=0
check() { if eval "$2" >/dev/null 2>&1; then echo "  PASS  $1"; else echo "  FAIL  $1"; fail=1; fi; }

AWS_P=$(out aws primary_bucket); AWS_R=$(out aws replica_bucket)
AZ_RG=$(out azure resource_group); AZ_P=$(out azure primary_account); AZ_R=$(out azure replica_account)

echo "AWS"
check "Primary versioning on"        "[[ \$(aws s3api get-bucket-versioning --bucket $AWS_P --query Status --output text) == Enabled ]]"
check "Primary encrypted with KMS"   "[[ \$(aws s3api get-bucket-encryption --bucket $AWS_P --query 'ServerSideEncryptionConfiguration.Rules[0].ApplyServerSideEncryptionByDefault.SSEAlgorithm' --output text) == aws:kms ]]"
check "Primary blocks public access" "[[ \$(aws s3api get-public-access-block --bucket $AWS_P --query 'PublicAccessBlockConfiguration.RestrictPublicBuckets' --output text) == True ]]"
check "Replication enabled with RTC" "[[ \$(aws s3api get-bucket-replication --bucket $AWS_P --query 'ReplicationConfiguration.Rules[0].Destination.ReplicationTime.Status' --output text) == Enabled ]]"
check "Deletes not replicated"       "[[ \$(aws s3api get-bucket-replication --bucket $AWS_P --query 'ReplicationConfiguration.Rules[0].DeleteMarkerReplication.Status' --output text) == Disabled ]]"
check "Replica Object Lock on"       "[[ \$(aws s3api get-object-lock-configuration --bucket $AWS_R --region ca-west-1 --query 'ObjectLockConfiguration.ObjectLockEnabled' --output text) == Enabled ]]"
check "Alarms exist"                 "[[ \$(aws cloudwatch describe-alarms --alarm-name-prefix skytech-ep01-$ENV --query 'length(MetricAlarms)') -ge 2 ]]"

echo "Azure"
q() { az storage account show -g "$AZ_RG" -n "$1" --query "$2" -o tsv; }
check "Shared keys disabled (both)"  "[[ \$(q $AZ_P allowSharedKeyAccess) == false && \$(q $AZ_R allowSharedKeyAccess) == false ]]"
check "Firewall default deny"        "[[ \$(q $AZ_P networkRuleSet.defaultAction) == Deny ]]"
check "Customer-managed key"         "[[ \$(q $AZ_P encryption.keySource) == Microsoft.Keyvault ]]"
check "TLS 1.2 minimum"              "[[ \$(q $AZ_P minimumTlsVersion) == TLS1_2 ]]"
check "Replica immutability on"      "[[ -n \$(q $AZ_R immutableStorageWithVersioning.immutabilityPolicy.state) ]]"
check "Versioning on (both)"         "[[ \$(az storage account blob-service-properties show -g $AZ_RG -n $AZ_P --query isVersioningEnabled -o tsv) == true && \$(az storage account blob-service-properties show -g $AZ_RG -n $AZ_R --query isVersioningEnabled -o tsv) == true ]]"
check "Soft delete on"               "[[ \$(az storage account blob-service-properties show -g $AZ_RG -n $AZ_P --query deleteRetentionPolicy.enabled -o tsv) == true ]]"
check "Object replication policy"    "[[ \$(az storage account or-policy list -g $AZ_RG --account-name $AZ_P --query 'length(@)' -o tsv) -ge 1 ]]"

if [[ $fail -eq 0 ]]; then echo "All checks passed."; else echo "Some checks failed. See docs/RUNBOOK.md."; exit 1; fi
