output "id" {
  description = "ID of the IPAM. Null when enabled is false."
  type        = string
  value       = one(aws_vpc_ipam.this[*].id)
}

output "arn" {
  description = "ARN of the IPAM. Null when enabled is false."
  type        = string
  value       = one(aws_vpc_ipam.this[*].arn)
}

output "scope_ids" {
  description = "ID of each scope: private, public and your own keys of scopes. Empty when enabled is false."
  type        = map(string)
  value       = local.scope_ids
}

output "pool_ids" {
  description = "ID of each pool, by key. Pass one to ipam.pool_id of network/vpc. Known only after the pool has its ranges."
  type        = map(string)
  value       = local.pool_ids
  depends_on  = [aws_vpc_ipam_pool_cidr.top, aws_vpc_ipam_pool_cidr.second, aws_vpc_ipam_pool_cidr.third, aws_vpc_ipam_pool_cidr_allocation.this]
}

output "pool_arns" {
  description = "ARN of each pool, by key. Pass them to shares[*].resource_arns of security/ram."
  type        = map(string)
  value       = local.pool_arns
  depends_on  = [aws_vpc_ipam_pool_cidr.top, aws_vpc_ipam_pool_cidr.second, aws_vpc_ipam_pool_cidr.third, aws_vpc_ipam_pool_cidr_allocation.this]
}

output "resource_discovery_id" {
  description = "ID of the resource discovery. Null without resource_discovery. The IPAM account passes it to resource_discovery_ids."
  type        = string
  value       = one(aws_vpc_ipam_resource_discovery.this[*].id)
}

output "resource_discovery_arn" {
  description = "ARN of the resource discovery. Null without resource_discovery. Pass it to shares[*].resource_arns of security/ram."
  type        = string
  value       = one(aws_vpc_ipam_resource_discovery.this[*].arn)
}

output "alarm_arns" {
  description = "ARN of each alarm, by alarm key. For a composite alarm."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
