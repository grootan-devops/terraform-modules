output "default_host_management_role_arn" {
  description = "ARN of the role that manages the EC2 instances, for key policies and bucket policies. Null without default_host_management."
  type        = string
  value       = local.host_role_arn
}

output "node_policy_json" {
  description = "What the role of a node needs for the sessions besides AmazonSSMManagedInstanceCore: your key, the log group, the S3 bucket and its key. For inline_policies of security/iam/role. The role of default_host_management has it already. Null when nothing is needed."
  type        = string
  value       = local.node_policy_needed ? jsonencode({ Version = "2012-10-17", Statement = local.node_statements }) : null
}

output "session_user_policies_json" {
  description = "Label of session_access to an IAM policy: start sessions on the nodes with these tags, only with these settings, and end only the own ones. For inline_policies of security/iam/role or a permission set."
  type        = map(string)
  value       = local.session_user_policies_json
}

output "automation_log_policy_json" {
  description = "Lets a runbook write the output of its scripts to the log group. For inline_policies of the role of the runbook. Null without automation_logs."
  type        = string
  value = one([
    for arn in module.automation_log_group[*].arn : jsonencode({
      Version = "2012-10-17"
      Statement = [
        { Sid = "WriteLogs", Effect = "Allow", Action = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"], Resource = [arn, "${arn}:*"] },
        { Sid = "FindLogGroups", Effect = "Allow", Action = ["logs:DescribeLogGroups"], Resource = ["*"] },
      ]
    })
  ])
}
