output "id" {
  description = "ID of the Gateway Load Balancer (the provider ID is the ARN)."
  value       = aws_lb.this.id
}

output "arn" {
  description = "ARN of the Gateway Load Balancer."
  value       = aws_lb.this.arn
}

output "name" {
  description = "Name of the Gateway Load Balancer (truncated with a hash when the rendered name exceeds 32 characters)."
  value       = aws_lb.this.name
}

output "arn_suffix" {
  description = "ARN suffix of the Gateway Load Balancer (gwy/<name>/<id>), the CloudWatch LoadBalancer dimension."
  value       = aws_lb.this.arn_suffix
}

output "dns_name" {
  description = "DNS name of the Gateway Load Balancer, for diagnostics. Consumers connect through endpoint_service_name, not this name."
  value       = aws_lb.this.dns_name
}

output "target_group_arns" {
  description = "Map of target group key to ARN. Pass to an Auto Scaling group (target_group_arns) or other target registration."
  value       = { for key, tg in aws_lb_target_group.this : key => tg.arn }
}

output "target_group_arn_suffixes" {
  description = "Map of target group key to ARN suffix, the CloudWatch TargetGroup dimension."
  value       = { for key, tg in aws_lb_target_group.this : key => tg.arn_suffix }
}

output "listener_arn" {
  description = "ARN of the GWLB listener."
  value       = aws_lb_listener.this.arn
}

output "endpoint_service_id" {
  description = "ID of the VPC endpoint service. Null when endpoint_service.create is false."
  value       = one(aws_vpc_endpoint_service.this[*].id)
}

output "endpoint_service_arn" {
  description = "ARN of the VPC endpoint service. Null when endpoint_service.create is false."
  value       = one(aws_vpc_endpoint_service.this[*].arn)
}

output "endpoint_service_name" {
  description = "Service name of the VPC endpoint service. Consumers set it as service_name on their GatewayLoadBalancer aws_vpc_endpoint. Null when endpoint_service.create is false."
  value       = one(aws_vpc_endpoint_service.this[*].service_name)
}

output "endpoint_service_availability_zones" {
  description = "Availability Zones the VPC endpoint service is available in. Null when endpoint_service.create is false."
  value       = one(aws_vpc_endpoint_service.this[*].availability_zones)
}

output "alarm_arns" {
  description = "Map of alarm key to CloudWatch alarm ARN. Empty when alarms.create is false."
  value       = module.alarms.alarm_arns
}
