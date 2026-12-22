output "id" {
  description = "API ID."
  value       = aws_apigatewayv2_api.this.id
}

output "arn" {
  description = "API ARN."
  value       = aws_apigatewayv2_api.this.arn
}

output "name" {
  description = "Rendered API name <application>-<environment>-<name>."
  value       = aws_apigatewayv2_api.this.name
}

output "endpoint" {
  description = "Default endpoint of the API (https:// for HTTP, wss:// for WEBSOCKET). Output even when api.disable_execute_api_endpoint is true, in which case it does not answer. CloudFront origins use it."
  value       = aws_apigatewayv2_api.this.api_endpoint
}

output "execution_arn" {
  description = "Execution ARN prefix arn:<partition>:execute-api:<region>:<account>:<api-id>, for aws_lambda_permission source_arn and for WEBSOCKET @connections IAM policies."
  value       = aws_apigatewayv2_api.this.execution_arn
}

output "stage_arns" {
  description = "Map of stages key to stage ARN."
  value       = { for key, stage in aws_apigatewayv2_stage.this : key => stage.arn }
}

output "stage_invoke_urls" {
  description = "Map of stages key to stage invoke URL."
  value       = { for key, stage in aws_apigatewayv2_stage.this : key => stage.invoke_url }
}

output "stage_execution_arns" {
  description = "Map of stages key to stage execution ARN (execute-api ARN prefix of the stage)."
  value       = { for key, stage in aws_apigatewayv2_stage.this : key => stage.execution_arn }
}

output "authorizer_ids" {
  description = "Map of authorizers key to authorizer ID. Empty when authorizers is empty."
  value       = { for key, authorizer in aws_apigatewayv2_authorizer.this : key => authorizer.id }
}

output "authorizer_source_arns" {
  description = "Map of Lambda authorizers key to the source ARN API Gateway invokes the function with (<execution_arn>/authorizers/<id>). The module already grants it; use it for extra policies. Empty without Lambda authorizers."
  value       = { for key, authorizer in aws_apigatewayv2_authorizer.this : key => "${aws_apigatewayv2_api.this.execution_arn}/authorizers/${authorizer.id}" if var.authorizers[key].lambda != null }
}

output "custom_domains" {
  description = "Map of custom_domains key to { arn, target_domain_name, hosted_zone_id } for the caller's Route 53 alias record. All three are null for create = false entries."
  value = {
    for key, domain in var.custom_domains : key => domain.create ? {
      arn                = aws_apigatewayv2_domain_name.this[key].arn
      target_domain_name = aws_apigatewayv2_domain_name.this[key].domain_name_configuration[0].target_domain_name
      hosted_zone_id     = aws_apigatewayv2_domain_name.this[key].domain_name_configuration[0].hosted_zone_id
      } : {
      arn                = null
      target_domain_name = null
      hosted_zone_id     = null
    }
  }
}

output "vpc_link_ids" {
  description = "Map of vpc_links key to VPC link ID (created or referenced). Empty when vpc_links is empty."
  value       = { for key in keys(var.vpc_links) : key => local.vpc_link_ids[key] }
}

output "vpc_link_arns" {
  description = "Map of vpc_links key to VPC link ARN. Null for existing_id entries."
  value       = { for key in keys(var.vpc_links) : key => try(aws_apigatewayv2_vpc_link.this[key].arn, null) }
}

output "vpc_link_security_group_ids" {
  description = "Map of created vpc_links key to the link's security group ID. Allow ingress from it on the target load balancer's security group."
  value       = { for key, group in aws_security_group.vpc_link : key => group.id }
}

output "access_log_group_name" {
  description = "Name of the access-log group. Null when logging.enabled is false."
  value       = one(module.access_log_group[*].name)
}

output "access_log_group_arn" {
  description = "ARN of the access-log group. Null when logging.enabled is false."
  value       = one(module.access_log_group[*].arn)
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back from the key check."
  value       = data.aws_kms_key.this.arn
}

output "alarm_arns" {
  description = "Map of alarm key (<base>__<stage key>) to alarm ARN. Empty when alarms.create is false."
  value       = module.alarms.alarm_arns
}
