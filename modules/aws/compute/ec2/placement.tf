resource "aws_placement_group" "this" {
  count = var.placement.strategy == null ? 0 : 1

  name            = local.rendered_name
  strategy        = var.placement.strategy
  partition_count = var.placement.partitions
  tags            = local.tags
}

resource "aws_ec2_capacity_reservation" "this" {
  for_each = local.reservation_subnets

  availability_zone       = data.aws_subnet.this[each.value].availability_zone
  instance_type           = var.instance_type
  instance_platform       = data.aws_ami.this.platform_details
  instance_count          = var.capacity_reservation.servers_per_subnet
  instance_match_criteria = "targeted"
  end_date_type           = "unlimited"
  tenancy                 = var.placement.tenancy
  placement_group_arn     = var.placement.strategy == "cluster" ? one(aws_placement_group.this[*].arn) : null
  tags                    = local.tags
}
