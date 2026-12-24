output "arns" {
  description = "Key of repositories to the ARN, for IAM policies."
  type        = map(string)
  value       = { for key, repository in aws_ecr_repository.this : key => repository.arn }
}

output "ids" {
  description = "Key of repositories to the full name of the repository."
  type        = map(string)
  value       = { for key, repository in aws_ecr_repository.this : key => repository.name }
}

output "repository_urls" {
  description = "Key of repositories to the address for docker push and for the image of compute/ecs, compute/lambda and compute/batch. Add :<tag> or @<digest>."
  type        = map(string)
  value       = { for key, repository in aws_ecr_repository.this : key => repository.repository_url }
  depends_on  = [aws_ecr_repository_policy.this]
}

output "public_repository_urls" {
  description = "Key of public_repositories to its public address."
  type        = map(string)
  value       = { for key, repository in aws_ecrpublic_repository.this : key => repository.repository_uri }
}

output "pull_policy_json" {
  description = "Key of repositories to a policy that lets a role pull, for inline_policies of security/iam/role."
  type        = map(string)
  value       = local.access_policy_json.pull
}

output "push_policy_json" {
  description = "Key of repositories to a policy that lets a role push and pull, such as the role of your pipeline, for inline_policies of security/iam/role."
  type        = map(string)
  value       = local.access_policy_json.push
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
