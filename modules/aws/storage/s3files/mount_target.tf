resource "aws_s3files_mount_target" "this" {
  for_each = var.network.mount_targets

  file_system_id  = aws_s3files_file_system.this.id
  subnet_id       = each.value.subnet_id
  security_groups = toset(each.value.security_group_ids != null ? each.value.security_group_ids : var.network.security_group_ids)
  ip_address_type = each.value.ip_address_type
  ipv4_address    = each.value.ipv4_address
  ipv6_address    = each.value.ipv6_address

  # These read the subnets, so with subnet IDs unknown at plan they run during apply.
  lifecycle {
    precondition {
      condition     = length(distinct([for subnet in values(data.aws_subnet.mount_target) : subnet.vpc_id])) == 1
      error_message = "network.mount_targets subnets are in more than one VPC: ${jsonencode({ for key, subnet in data.aws_subnet.mount_target : key => subnet.vpc_id })}. Allowed: every mount target subnet in one VPC (one VPC per file system)."
    }

    precondition {
      condition     = length(distinct([for subnet in values(data.aws_subnet.mount_target) : subnet.availability_zone_id])) == length(data.aws_subnet.mount_target)
      error_message = "network.mount_targets put more than one mount target in an Availability Zone: ${jsonencode({ for key, subnet in data.aws_subnet.mount_target : key => subnet.availability_zone_id })}. Allowed: at most one mount target per Availability Zone."
    }

    precondition {
      condition     = !contains(["IPV6_ONLY", "DUAL_STACK"], coalesce(each.value.ip_address_type, "IPV4_ONLY")) || try(length(data.aws_subnet.mount_target[each.key].ipv6_cidr_block) > 0, false)
      error_message = "network.mount_targets.${each.key} uses ip_address_type ${coalesce(each.value.ip_address_type, "null")}, but subnet ${each.value.subnet_id} has no IPv6 CIDR block. Allowed: IPV6_ONLY or DUAL_STACK only in a subnet with an IPv6 CIDR block."
    }
  }
}
