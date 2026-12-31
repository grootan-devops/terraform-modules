output "id" {
  description = "ID of the API, for example for a target of an AgentCore gateway."
  type        = string
  value       = aws_api_gateway_rest_api.this.id
}

output "arn" {
  description = "ARN of the API, for IAM policies of people and roles that change it."
  type        = string
  value       = aws_api_gateway_rest_api.this.arn
}

output "execution_arn" {
  description = "Start of the ARN of every route. For your own policy for single routes: execute-api:Invoke on <execution_arn>/<stage>/<METHOD>/<path>."
  type        = string
  value       = aws_api_gateway_rest_api.this.execution_arn
}

output "stage_arn" {
  description = "ARN of the stage, for a web ACL that is attached somewhere else."
  type        = string
  value       = aws_api_gateway_stage.this.arn
}

output "url" {
  description = "Address of the API, without a / at the end: the default address when it is on, else the one of the domain. For environment variables of the callers."
  type        = string
  value       = local.default_endpoint ? aws_api_gateway_stage.this.invoke_url : trimsuffix("https://${var.domain.name}/${local.domain_base_path}", "/")
  depends_on  = [aws_api_gateway_base_path_mapping.this, aws_apigatewayv2_routing_rule.this]
}

output "version" {
  description = "Fingerprint of the API. It changes only when callers see a change. Note it before a canary and pass it as stable_version."
  type        = string
  value       = local.version
}

output "invoke_policy_json" {
  description = "IAM policy that may call every route with the authorizer iam, with openapi the whole stage. For inline_policies of security/iam/role. Null without such a route."
  type        = string
  value = length(local.iam_route_arns) == 0 ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "CallApi"
      Effect   = "Allow"
      Action   = ["execute-api:Invoke"]
      Resource = [for route in local.iam_route_arns : "${aws_api_gateway_rest_api.this.execution_arn}/${aws_api_gateway_stage.this.stage_name}/${route}"]
    }]
  })
}

output "domain_target" {
  description = "Name for the alias record of the domain, for network/route53. Null without a public domain made here."
  type        = string
  value       = local.is_private ? null : one([for domain in aws_api_gateway_domain_name.this : var.endpoint.type == "EDGE" ? domain.cloudfront_domain_name : domain.regional_domain_name])
}

output "domain_zone_id" {
  description = "Hosted zone ID of domain_target, for the same alias record."
  type        = string
  value       = local.is_private ? null : one([for domain in aws_api_gateway_domain_name.this : var.endpoint.type == "EDGE" ? domain.cloudfront_zone_id : domain.regional_zone_id])
}

output "domain_arn" {
  description = "ARN of the domain made here. Share a private one with other accounts through security/ram. Null without."
  type        = string
  value       = one(aws_api_gateway_domain_name.this[*].arn)
}

output "domain_id" {
  description = "ID of the private domain made here, for domain.id of another call. Null without."
  type        = string
  value       = local.is_private ? one(aws_api_gateway_domain_name.this[*].domain_name_id) : null
}

output "role_arn" {
  description = "Role that calls the AWS services, for the policy of a queue, event bus or KMS key. Null when no route needs it."
  type        = string
  value       = local.uses_role ? local.role_arn : null
}

output "vpc_link_ids" {
  description = "Label to the ID of each VPC link, for vpc_links[*].existing of another API."
  type        = map(string)
  value       = local.vpc_link_ids
}

output "backend_certificate" {
  description = "Public certificate (PEM) that your backends must trust, when backend_certificate.create is true. Null without."
  type        = string
  value       = one(aws_api_gateway_client_certificate.this[*].pem_encoded_certificate)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
