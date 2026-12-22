output "id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}

output "arn" {
  description = "VPC ARN."
  value       = aws_vpc.this.arn
}

output "name" {
  description = "Rendered VPC name <application>-<environment>-<name> (the Name tag)."
  value       = local.rendered_name
}

output "cidr_block" {
  description = "IPv4 CIDR block of the VPC."
  value       = aws_vpc.this.cidr_block
}

output "ipv6_cidr_block" {
  description = "Amazon-provided IPv6 /56 of the VPC (known after apply). Null when ipv6.enabled = false."
  value       = local.ipv6_cidr_block
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "availability_zone_names" {
  description = "AZ names in index order; subnet, route table and NAT keys use these indexes."
  value       = local.azs
}

output "subnet_ids" {
  description = "Subnet IDs per tier in AZ order. Keys public, private and intra are always present; an unused tier is an empty list."
  value = {
    for tier in ["public", "private", "intra"] : tier => [
      for index, az in local.azs : aws_subnet.this["${tier}-${index}"].id if contains(keys(local.subnets), "${tier}-${index}")
    ]
  }
}

output "route_table_ids" {
  description = "Route table IDs per tier. Keys public, private and intra are always present; private has one per AZ in AZ order; an unused tier is an empty list."
  value = {
    for tier in ["public", "private", "intra"] : tier => (
      tier == "private"
      ? [for index, az in local.azs : aws_route_table.this["private-${index}"].id if contains(keys(local.route_tables), "private-${index}")]
      : [for key, rt in local.route_tables : aws_route_table.this[key].id if rt.tier == tier]
    )
  }
}

output "default_security_group_id" {
  description = "ID of the adopted default security group (no rules)."
  value       = aws_default_security_group.this.id
}

output "internet_gateway_id" {
  description = "Internet gateway ID. Null when no public tier and nat.mode = none."
  value       = one(aws_internet_gateway.this[*].id)
}

output "egress_only_internet_gateway_id" {
  description = "Egress-only internet gateway ID. Null when ipv6.enabled = false."
  value       = one(aws_egress_only_internet_gateway.this[*].id)
}

output "nat_gateway_ids" {
  description = "NAT gateway IDs keyed regional or by AZ index. Empty when nat.mode = none."
  value       = { for key, nat in aws_nat_gateway.this : key => nat.id }
}

output "nat_public_ips" {
  description = "NAT gateway public IPs keyed like nat_gateway_ids. A regional gateway lists the addresses AWS reports per AZ (known after apply). Empty when nat.mode = none."
  value = {
    for key, nat in aws_nat_gateway.this : key => (
      key == "regional" ? [for address in nat.regional_nat_gateway_address : address.public_ip] : [nat.public_ip]
    )
  }
}

output "vpc_endpoint_ids" {
  description = "VPC endpoint IDs keyed gateway:<key> and interface:<service>. Empty when no endpoints are set."
  value = merge(
    { for key, endpoint in aws_vpc_endpoint.gateway : "gateway:${key}" => endpoint.id },
    { for key, endpoint in aws_vpc_endpoint.interface : "interface:${key}" => endpoint.id },
  )
}

output "endpoint_security_group_id" {
  description = "ID of the interface endpoint security group. Null without interface endpoints."
  value       = one(aws_security_group.endpoints[*].id)
}

output "dhcp_options_id" {
  description = "DHCP options set ID. Null when dhcp_options.create = false."
  value       = one(aws_vpc_dhcp_options.this[*].id)
}

output "flow_log_id" {
  description = "Flow log ID. Null when logging.create = false."
  value       = one(aws_flow_log.this[*].id)
}

output "flow_log_group_arn" {
  description = "Flow log group ARN (without :*). Null when logging.create = false."
  value       = try(module.flow_log_group[0].arn, null)
}

output "role_arn" {
  description = "Flow log delivery role ARN. Null when logging.create = false."
  value       = try(module.flow_log_role[0].arn, null)
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create = false."
  value       = try(module.alarms[0].alarm_arns, {})
}
