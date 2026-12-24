output "id" {
  description = "ID of the Macie account."
  type        = string
  value       = aws_macie2_account.this.id
}

output "service_role_arn" {
  description = "ARN of the role of AWS that reads the buckets, for the policy of a bucket or key that blocks it."
  type        = string
  value       = aws_macie2_account.this.service_role
}

output "bucket_policy_statements" {
  description = "For policy_statements of storage/s3/standard: lets Macie write into the bucket. The same for every bucket, and known before the first apply."
  type = map(object({
    principals        = list(object({ type = string, identifiers = list(string) }))
    actions           = list(string)
    resource_suffixes = list(string)
    conditions        = list(object({ test = string, variable = string, values = list(string) }))
  }))
  value = local.bucket_policy_statements
}

output "job_ids" {
  description = "Name of each job to its ID."
  type        = map(string)
  value       = { for key, job in aws_macie2_classification_job.this : key => job.id }
}

output "data_identifier_ids" {
  description = "Label of each own pattern to its ID."
  type        = map(string)
  value       = { for key, identifier in aws_macie2_custom_data_identifier.this : key => identifier.id }
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
