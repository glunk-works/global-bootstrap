output "state_bucket_name" {
  description = "The name of the S3 bucket used for OpenTofu state."
  value       = aws_s3_bucket.state_bucket.bucket
}

output "dynamodb_table_name" {
  description = "The name of the DynamoDB table used for state locking."
  value       = aws_dynamodb_table.state_locks.name
}

output "github_actions_role_arns" {
  description = "A map of IAM Role ARNs to be used in the GitHub Actions workflows for each project."
  value       = { for k, v in aws_iam_role.github_actions_role : k => v.arn }
}

output "github_actions_plan_role_arns" {
  description = "Map of read-only PR-time `tofu plan` role ARNs, for projects with plan_role = true. Feed into the consuming repo's AWS_PLAN_ROLE_ARN."
  value       = { for k, v in aws_iam_role.github_actions_plan_role : k => v.arn }
}

output "findings_bucket_name" {
  description = "The name of the centralized S3 findings archive."
  value       = aws_s3_bucket.findings_bucket.bucket
}

output "findings_kms_key_arn" {
  description = "The ARN of the KMS key used to encrypt the findings bucket."
  value       = aws_kms_key.findings_key.arn
}

output "state_kms_key_arn" {
  description = "The ARN of the KMS key for OpenTofu state bucket encryption (BR-D22). Not yet wired into state_bucket's encryption config -- see main.tf's comment."
  value       = aws_kms_key.state_key.arn
}

output "bounty_scanner_s3_writer_role_arn" {
  description = "ARN of the chain-only S3 writer role for bounty-infra's per-scan Vultr VM (SE, BI-D5). Store as the AWS_SCANNER_WRITER_ROLE_ARN secret of bounty-infra's scan Environment."
  value       = aws_iam_role.bounty_scanner_s3_writer.arn
}

output "bootstrap_plan_role_arn" {
  description = "ARN of the read-only PR-time plan role for this repo's own infra/. Store as the AWS_PLAN_ROLE_ARN secret of this repo's pr-plan Environment."
  value       = aws_iam_role.bootstrap_plan_role.arn
}
