output "id" {
  description = "ARN of the certificate. ACM has no other ID. Null without domain_name."
  type        = string
  value       = local.arn
}

output "arn" {
  description = "ARN of the certificate. Pass it to certificate_arn of network/load-balancer and other modules. It is ready only when the certificate is issued, unless wait_minutes is 0. Null without domain_name."
  type        = string
  value       = local.arn
}

output "validation_records" {
  description = "Name to its validation record as name, type, ttl and values, for another DNS service or records of network/route53/zone. A name and its wildcard have the same record. Empty with email and private_ca."
  type        = map(object({ name = string, type = string, ttl = number, values = list(string) }))
  value       = local.validation_records
}

output "acme_endpoint_arn" {
  description = "ARN of the ACME endpoint. Null without acme."
  type        = string
  value       = local.acme_endpoint_arn
}

output "acme_directory_url" {
  description = "Address that an ACME client gets as its server. Null without acme."
  type        = string
  value       = one([for endpoint in aws_cloudcontrolapi_resource.acme_endpoint : jsondecode(endpoint.properties).EndpointUrl])
}

output "acme_client_arns" {
  description = "Label of each acme.clients entry to the ARN of its binding. A person reads the credentials with it: aws acm get-acme-external-account-binding-credentials. The credentials are never in Terraform."
  type        = map(string)
  value       = { for label, client in aws_cloudcontrolapi_resource.acme_client : label => client.id }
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
