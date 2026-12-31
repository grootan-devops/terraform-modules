output "id" {
  description = "Name of the workgroup, which is its ID in Athena."
  type        = string
  value       = aws_athena_workgroup.this.id
}

output "arn" {
  description = "ARN of the workgroup, for policies of roles."
  type        = string
  value       = aws_athena_workgroup.this.arn
}

output "name" {
  description = "Name of the workgroup, for steps of integration/step-functions, drivers and dashboards. With capacity it is ready when the own computers are."
  type        = string
  value       = aws_athena_workgroup.this.name
  depends_on  = [aws_cloudcontrolapi_resource.capacity]
}

output "user_policy_json" {
  description = "IAM policy for a role that runs queries in this workgroup, reads the results and reads what access names. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.policy_json.user
}

output "writer_policy_json" {
  description = "IAM policy for a role that also writes with SQL (CREATE TABLE AS, INSERT, MERGE) to what access names, such as a pipeline. It includes what user_policy_json allows."
  type        = string
  value       = local.policy_json.writer
}

output "saved_query_ids" {
  description = "Name of each saved query to its ID, for apps that start it with GetNamedQuery."
  type        = map(string)
  value       = { for name, saved in aws_athena_named_query.this : name => saved.id }
}

output "data_catalog_arns" {
  description = "Name of each entry of data_catalogs to its ARN, for policies of roles."
  type        = map(string)
  value       = { for name, catalog in aws_athena_data_catalog.this : name => catalog.arn }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
