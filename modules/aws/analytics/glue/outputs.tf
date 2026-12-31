output "database_names" {
  description = "Label of each database, also of linked_databases, to its name here, for SQL, and for database_names of other modules such as analytics/lake-formation."
  type        = map(string)
  value       = local.database_names
}

output "table_names" {
  description = "Label of each table to <database>.<table>, for SQL."
  type        = map(string)
  value       = { for label, table in merge(aws_glue_catalog_table.iceberg, aws_glue_catalog_table.files) : label => "${table.database_name}.${table.name}" }
}

output "job_names" {
  description = "Label of each job to its name, to start it from Step Functions, analytics/pipeline or an app."
  type        = map(string)
  value       = { for label, job in aws_glue_job.this : label => job.name }
}

output "job_arns" {
  description = "Label of each job to its ARN, for the policy of whoever starts it."
  type        = map(string)
  value       = { for label, job in aws_glue_job.this : label => job.arn }
}

output "job_role_arns" {
  description = "Label of each job to the ARN of its role, for bucket policies, key policies and grants of Lake Formation."
  type        = map(string)
  value       = { for label, job in var.jobs : label => job.role == null ? module.job_roles[label].arn : job.role.arn }
}

output "crawler_names" {
  description = "Label of each crawler to its name, to start it."
  type        = map(string)
  value       = { for label, crawler in aws_glue_crawler.this : label => crawler.name }
}

output "crawler_arns" {
  description = "Label of each crawler to its ARN, for the policy of whoever starts it."
  type        = map(string)
  value       = { for label, crawler in aws_glue_crawler.this : label => crawler.arn }
}

output "crawler_role_arns" {
  description = "Label of each crawler to the ARN of its role, for bucket policies, key policies and grants of Lake Formation."
  type        = map(string)
  value       = { for label, crawler in var.crawlers : label => crawler.role == null ? module.crawler_roles[label].arn : crawler.role.arn }
}

output "connection_names" {
  description = "Label of each connection to its name, for scripts."
  type        = map(string)
  value       = { for label, connection in aws_glue_connection.this : label => connection.name }
}

output "quality_rule_names" {
  description = "Label of each entry of quality_rules to its name, for arguments of a job."
  type        = map(string)
  value       = { for label, rules in aws_glue_data_quality_ruleset.this : label => rules.name }
}

output "workflow_names" {
  description = "Label of each workflow to its name."
  type        = map(string)
  value       = { for label, workflow in aws_glue_workflow.this : label => workflow.name }
}

output "workflow_arns" {
  description = "Label of each workflow to its ARN, for a rule of integration/eventbridge/rules that starts it."
  type        = map(string)
  value       = { for label, workflow in aws_glue_workflow.this : label => workflow.arn }
}

output "schema_arns" {
  description = "Label of each schema to its ARN, for producers and consumers."
  type        = map(string)
  value       = { for label, schema in aws_glue_schema.this : label => schema.arn }
}

output "zero_etl_role_arns" {
  description = "Label of each target of zero_etl to the ARN of the role that writes there, for grants of Lake Formation, bucket policies and key policies."
  type        = map(string)
  value       = local.zero_etl_role_arns
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "alert_rule_arns" {
  description = "Rule of each alert to its ARN, <label>-<kind>. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
