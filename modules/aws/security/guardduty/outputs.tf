output "id" {
  description = "ID of the detector. Null when there is none."
  type        = string
  value       = local.detector_id
}

output "arn" {
  description = "ARN of the detector, for the policy of the bucket and the key. Null without create_detector."
  type        = string
  value       = one(aws_guardduty_detector.this[*].arn)
}

output "bucket_policy_statements" {
  description = "For policy_statements of storage/s3/standard: lets GuardDuty write into the bucket. The same for every bucket, and known before the first apply."
  type = map(object({
    principals        = list(object({ type = string, identifiers = list(string) }))
    actions           = list(string)
    resource_suffixes = list(string)
    conditions        = list(object({ test = string, variable = string, values = list(string) }))
  }))
  value = local.bucket_policy_statements
}

output "malware_scan_arns" {
  description = "Label of each scan to the ARN of its plan."
  type        = map(string)
  value       = { for key, plan in aws_guardduty_malware_protection_plan.this : key => plan.arn }
}

output "scan_role_arns" {
  description = "Label of each scan to the ARN of its role, for the policy of the key."
  type        = map(string)
  value       = { for key, scan in var.malware_scans : key => scan.role != null ? scan.role.arn : module.scan_role[key].arn }
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
