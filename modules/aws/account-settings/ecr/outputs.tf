output "id" {
  description = "ID of the registry, which is the ID of the account. Another account uses it in replication.accounts."
  type        = string
  value       = aws_ecr_registry_scanning_configuration.this.registry_id
}

output "signing_policy_json" {
  description = "Label of each entry in signing to a policy that lets a role sign, for inline_policies of security/iam/role. Each role that pushes needs it next to push_policy_json of compute/ecr."
  type        = map(string)
  value = {
    for label, arn in local.signing_profile_arns : label => jsonencode({
      Version   = "2012-10-17"
      Statement = [{ Sid = "SignImages", Effect = "Allow", Action = ["signer:SignPayload"], Resource = [arn] }]
    })
  }
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
