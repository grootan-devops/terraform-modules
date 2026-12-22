resource "aws_efs_mount_target" "this" {
  for_each = var.network.subnets

  file_system_id  = aws_efs_file_system.this.id
  subnet_id       = each.value
  security_groups = var.network.security_group_ids

  # Late checks: they run at plan when the subnet and group IDs are known, otherwise at apply.
  lifecycle {
    # L1
    precondition {
      condition     = length(distinct([for subnet in values(data.aws_subnet.this) : subnet.vpc_id])) == 1
      error_message = "network.subnets are in more than one VPC: ${jsonencode({ for label, subnet in data.aws_subnet.this : label => subnet.vpc_id })}. Allowed: every subnet in one VPC (EFS allows mount targets in one VPC per file system)."
    }

    # L2
    precondition {
      condition     = length(distinct([for subnet in values(data.aws_subnet.this) : subnet.availability_zone])) == length(data.aws_subnet.this) && (!var.ha.multi_az || length(data.aws_subnet.this) >= 2)
      error_message = "network.subnets share an Availability Zone: ${jsonencode({ for label, subnet in data.aws_subnet.this : label => subnet.availability_zone })}. Allowed: one subnet per AZ (one mount target per AZ), at least 2 AZs when ha.multi_az = true."
    }

    # L3
    precondition {
      condition     = alltrue([for group in values(data.aws_security_group.this) : contains([for subnet in values(data.aws_subnet.this) : subnet.vpc_id], group.vpc_id)])
      error_message = "network.security_group_ids are not in the subnets' VPC: ${jsonencode({ for index, group in data.aws_security_group.this : group.id => group.vpc_id })} against ${jsonencode(distinct([for subnet in values(data.aws_subnet.this) : subnet.vpc_id]))}. Allowed: groups in the VPC of network.subnets."
    }

    precondition {
      condition     = alltrue([for group in values(data.aws_security_group.this) : group.name != "default"])
      error_message = "network.security_group_ids include the VPC default security group: ${jsonencode([for group in values(data.aws_security_group.this) : group.id if group.name == "default"])}. Allowed: dedicated mount target groups that allow inbound TCP 2049 from your clients only."
    }

    # L4
    precondition {
      condition     = var.ha.multi_az || alltrue([for subnet in values(data.aws_subnet.this) : subnet.availability_zone == var.ha.availability_zone_name])
      error_message = "ha.availability_zone_name is ${jsonencode(var.ha.availability_zone_name)} but network.subnets are in ${jsonencode({ for label, subnet in data.aws_subnet.this : label => subnet.availability_zone })}. Allowed: a One Zone file system's subnet in its availability_zone_name."
    }
  }
}
