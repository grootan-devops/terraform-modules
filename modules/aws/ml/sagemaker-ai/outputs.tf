output "id" {
  description = "ID of the primary resource: the domain when domain.create is true, otherwise the endpoint."
  value       = local.domain != null ? local.domain.id : local.endpoint.id
}

output "arn" {
  description = "ARN of the primary resource: the domain when domain.create is true, otherwise the endpoint."
  value       = local.domain != null ? local.domain.arn : local.endpoint.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>, used for the domain, model, endpoint configuration and endpoint."
  value       = local.rendered_name
}

output "domain_id" {
  description = "Domain ID. Null when domain.create is false."
  value       = local.domain != null ? local.domain.id : null
}

output "endpoint_name" {
  description = "Endpoint name. Null when endpoint.create is false. Invoke the endpoint through the SageMaker runtime API inside the VPC."
  value       = local.endpoint != null ? local.endpoint.name : null
}

output "endpoint_arn" {
  description = "Endpoint ARN. Null when endpoint.create is false."
  value       = local.endpoint != null ? local.endpoint.arn : null
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the domain's storage and the endpoint volumes, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
