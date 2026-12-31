output "id" {
  description = "ID of the VPC. Pass it to the vpc_id input of other modules."
  type        = string
  value       = aws_vpc.this.id
}

output "arn" {
  description = "ARN of the VPC."
  type        = string
  value       = aws_vpc.this.arn
}

output "cidr_block" {
  description = "Main IPv4 range. Use it in security group rules and in routes of other networks."
  type        = string
  value       = aws_vpc.this.cidr_block
}

output "cidr_blocks" {
  description = "All IPv4 ranges: the main one first, then secondary_cidr_blocks in your order."
  type        = list(string)
  value       = concat([aws_vpc.this.cidr_block], [for cidr in var.secondary_cidr_blocks : aws_vpc_ipv4_cidr_block_association.this[cidr].cidr_block])
}

output "ipv6_cidr_block" {
  description = "IPv6 range. Null when IPv6 is off."
  type        = string
  value       = var.ipv6.enabled ? aws_vpc.this.ipv6_cidr_block : null
}

output "availability_zones" {
  description = "Names of all zones that have a subnet, sorted."
  type        = list(string)
  value       = local.availability_zones
}

output "subnet_ids" {
  description = "Tier to the list of its subnet IDs, sorted by zone name. Ready only when the routes, network ACLs and endpoints of the module are ready."
  type        = map(list(string))
  value       = { for tier, subnet in var.subnets : tier => [for zone in keys(subnet.cidr_blocks) : aws_subnet.this["${tier}/${zone}"].id] }

  depends_on = [
    aws_route_table_association.this, aws_route.internet, aws_route.internet_ipv6, aws_route.nat, aws_route.egress_only_ipv6,
    aws_network_acl.this, aws_vpc_endpoint.gateway, aws_vpc_dhcp_options_association.this,
    aws_vpc_block_public_access_exclusion.vpc, aws_vpc_block_public_access_exclusion.subnet,
  ]
}

output "subnet_ids_by_zone" {
  description = "Tier to zone name to subnet ID. Tiers and zones are known at plan. Ready at the same time as subnet_ids."
  type        = map(map(string))
  value       = { for tier, subnet in var.subnets : tier => { for zone in keys(subnet.cidr_blocks) : zone => aws_subnet.this["${tier}/${zone}"].id } }

  depends_on = [
    aws_route_table_association.this, aws_route.internet, aws_route.internet_ipv6, aws_route.nat, aws_route.egress_only_ipv6,
    aws_network_acl.this, aws_vpc_endpoint.gateway, aws_vpc_dhcp_options_association.this,
    aws_vpc_block_public_access_exclusion.vpc, aws_vpc_block_public_access_exclusion.subnet,
  ]
}

output "subnet_arns" {
  description = "Tier to the list of its subnet ARNs, sorted by zone name. Pass them to security/ram to share subnets with other accounts."
  type        = map(list(string))
  value       = { for tier, subnet in var.subnets : tier => [for zone in keys(subnet.cidr_blocks) : aws_subnet.this["${tier}/${zone}"].arn] }
}

output "route_table_ids" {
  description = "Route table IDs by <tier>, or by <tier>-<zone> when the tier has route_table_per_zone. The keys are known at plan. Pass them to modules that add routes."
  type        = map(string)
  value       = { for key, table in aws_route_table.this : key => table.id }
}

output "nat_public_ips" {
  description = "Fixed public addresses of the NAT gateway, sorted by zone, for the allowlist of a partner. Empty without NAT."
  type        = list(string)
  value       = flatten([for zone, ids in local.nat_allocation_ids : [for index in range(length(ids)) : local.nat_public_ips["${zone}-${index + 1}"]]])
}

output "nat_gateway_ids" {
  description = "IDs of the NAT gateways: one entry, or empty without NAT."
  type        = list(string)
  value       = aws_nat_gateway.this[*].id
}

output "default_security_group_id" {
  description = "ID of the default security group of the VPC. It has no rules, so nothing that uses it can send or receive traffic."
  type        = string
  value       = aws_default_security_group.this.id
}

output "flow_log_group_name" {
  description = "Name of the log group of the flow logs, for metric filters, queries and observability/cloudwatch/export. Null when flow_logs.cloudwatch is off."
  type        = string
  value       = one(module.flow_log_group[*].name)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
