output "primary_bucket" { value = aws_s3_bucket.primary.id }
output "replica_bucket" { value = aws_s3_bucket.replica.id }
output "primary_region" { value = aws_s3_bucket.primary.region }
output "replica_region" { value = aws_s3_bucket.replica.region }
output "primary_kms_key_arn" { value = aws_kms_key.primary.arn }
output "replica_kms_key_arn" { value = aws_kms_key.replica.arn }
output "alerts_topic_arn" { value = aws_sns_topic.alerts.arn }
output "replication_role_arn" { value = aws_iam_role.replication.arn }
