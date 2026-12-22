output "arn" {
  description = "ARN of Security Hub in this account and Region. Null when enabled is false."
  type        = string
  value       = one([for hub in aws_cloudcontrolapi_resource.hub : jsondecode(hub.properties).HubV2Arn])
}
