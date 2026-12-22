output "id" {
  description = "GraphQL API ID."
  value       = aws_appsync_graphql_api.this.id
}

output "arn" {
  description = "GraphQL API ARN."
  value       = aws_appsync_graphql_api.this.arn
}

output "name" {
  description = "GraphQL API name (<application>-<environment>-<name>)."
  value       = aws_appsync_graphql_api.this.name
}

output "kms_key_arn" {
  description = "The caller's KMS key ARN that encrypts the API log group. Never null."
  value       = var.kms_key_arn
}

output "endpoint" {
  description = "GraphQL endpoint URL (the GRAPHQL entry of uris)."
  value       = lookup(aws_appsync_graphql_api.this.uris, "GRAPHQL", null)
}

output "uris" {
  description = "Map with the GRAPHQL (HTTPS) and REALTIME (WebSocket) endpoint URLs of the API."
  value = {
    GRAPHQL  = lookup(aws_appsync_graphql_api.this.uris, "GRAPHQL", null)
    REALTIME = lookup(aws_appsync_graphql_api.this.uris, "REALTIME", null)
  }
}

output "role_arn" {
  description = "ARN of the role AppSync assumes to write logs to the API log group."
  value       = module.logging_role.arn
}

output "data_source_role_arns" {
  description = "Map of data source name to the ARN of the role the module created for it. Data sources without a role (NONE, HTTP without iam_signing) are absent; {} when there are none."
  value       = local.data_source_role_arns
}

output "data_source_arns" {
  description = "Map of data source name to data source ARN; {} when data_sources is empty."
  value       = { for key, source in aws_appsync_datasource.this : key => source.arn }
}

output "log_group_name" {
  description = "Name of the API log group (/aws/appsync/apis/<api id>)."
  value       = module.log_group.name
}

output "log_group_arn" {
  description = "ARN of the API log group, without the :* suffix."
  value       = module.log_group.arn
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN; {} when alarms are off."
  value       = module.alarms.alarm_arns
}

output "custom_domain" {
  description = "Custom domain target for the caller's DNS record: domain_name, appsync_domain_name (the CloudFront name to alias or CNAME to) and hosted_zone_id. null when custom_domain.create = false."
  value = var.custom_domain.create ? {
    domain_name         = aws_appsync_domain_name.this["this"].domain_name
    appsync_domain_name = aws_appsync_domain_name.this["this"].appsync_domain_name
    hosted_zone_id      = aws_appsync_domain_name.this["this"].hosted_zone_id
  } : null
}
