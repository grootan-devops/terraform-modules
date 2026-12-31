output "id" {
  description = "ID of the endpoint service."
  type        = string
  value       = aws_vpc_endpoint_service.this.id
}

output "arn" {
  description = "ARN of the endpoint service, for IAM policies of who manages it."
  type        = string
  value       = aws_vpc_endpoint_service.this.arn
}

output "service_name" {
  description = "Name that consumers give in endpoints[*].service_name of network/vpc-endpoint. Ready when the allowed principals and notifications are ready."
  type        = string
  value       = aws_vpc_endpoint_service.this.service_name
  depends_on  = [aws_vpc_endpoint_service_allowed_principal.this, aws_vpc_endpoint_connection_notification.this]
}

output "availability_zones" {
  description = "Zones of the service. A consumer picks subnets in these zones."
  type        = set(string)
  value       = aws_vpc_endpoint_service.this.availability_zones
}

output "private_dns_name_configuration" {
  description = "The record that proves you own private_dns.name: name, type, value and state. Null without private_dns."
  type        = object({ name = string, type = string, value = string, state = string })
  value = one([
    for configuration in var.private_dns == null ? [] : aws_vpc_endpoint_service.this.private_dns_name_configuration :
    { name = configuration.name, type = configuration.type, value = configuration.value, state = configuration.state }
  ])
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
