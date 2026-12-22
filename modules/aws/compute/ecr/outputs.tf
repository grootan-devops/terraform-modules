output "id" {
  description = "Repository name (the provider's resource identity)."
  value       = aws_ecr_repository.this.name
}

output "arn" {
  description = "Repository ARN."
  value       = aws_ecr_repository.this.arn
}

output "name" {
  description = "Repository name <application>-<environment>-<name>."
  value       = aws_ecr_repository.this.name
}

output "repository_url" {
  description = "Repository URL <account>.dkr.ecr.<region>.amazonaws.com/<name>, the image reference prefix consumers use."
  value       = aws_ecr_repository.this.repository_url
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the repository, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "pull_policy_json" {
  description = "IAM identity policy JSON for pull roles: ecr:GetAuthorizationToken on * and ecr:BatchGetImage, ecr:GetDownloadUrlForLayer on the repository. The module attaches it to nothing."
  value       = local.pull_policy_json
}

output "push_policy_json" {
  description = "IAM identity policy JSON for push roles: ecr:GetAuthorizationToken on * and the five layer upload and PutImage actions on the repository. The module attaches it to nothing."
  value       = local.push_policy_json
}
