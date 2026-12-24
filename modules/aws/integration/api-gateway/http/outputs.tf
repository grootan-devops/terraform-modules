output "id" {
  description = "ID of the API."
  type        = string
  value       = aws_apigatewayv2_api.this.id
}

output "arn" {
  description = "ARN of the API."
  type        = string
  value       = aws_apigatewayv2_api.this.arn
}

output "url" {
  description = "Address for the clients, https:// or wss://, without / at the end: your own domain, or else the one that AWS made. For the app and for the origin of network/cloudfront."
  type        = string
  value       = local.public_url
  depends_on  = [aws_apigatewayv2_api_mapping.this]
}

output "domain_target" {
  description = "DNS name for the alias record of your domain, for network/route53. Null when this call creates no domain."
  type        = string
  value       = one(aws_apigatewayv2_domain_name.this[*].domain_name_configuration[0].target_domain_name)
}

output "domain_zone_id" {
  description = "Hosted zone ID for the same alias record. Null when this call creates no domain."
  type        = string
  value       = one(aws_apigatewayv2_domain_name.this[*].domain_name_configuration[0].hosted_zone_id)
}

output "invoke_policy_json" {
  description = "IAM policy that may call every route with the authorizer iam. For inline_policies of security/iam/role."
  type        = string
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "CallApi"
      Effect   = "Allow"
      Action   = ["execute-api:Invoke"]
      Resource = ["${aws_apigatewayv2_stage.this.execution_arn}/*"]
    }]
  })
}

output "send_policy_json" {
  description = "WebSocket: IAM policy that sends messages to connected clients and closes connections. For inline_policies of the role of your function. Null for HTTP."
  type        = string
  value = local.is_http ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "SendToClients"
      Effect   = "Allow"
      Action   = ["execute-api:ManageConnections"]
      Resource = [for method in ["DELETE", "GET", "POST"] : "${aws_apigatewayv2_stage.this.execution_arn}/${method}/@connections/*"]
    }]
  })
}

output "send_url" {
  description = "WebSocket: endpoint for PostToConnection, for the environment variables of your function. Null for HTTP."
  type        = string
  value       = local.is_http ? null : replace(local.public_url, "wss://", "https://")
}

output "role_arn" {
  description = "ARN of the role that calls the AWS services, for the policy of a queue or key in another account. Null without aws_service."
  type        = string
  value       = local.has_service_routes ? local.service_role_arn : null
}

output "vpc_link_ids" {
  description = "Label to ID of each VPC link, for vpc_links[*].existing of another API."
  type        = map(string)
  value       = local.vpc_link_ids
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty while the alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
