resource "aws_db_subnet_group" "this" {
  name        = local.subnet_group_name
  description = "DB subnet group of RDS instance ${local.identifier}"
  subnet_ids  = [for subnet in data.aws_subnet.this : subnet.id]
  tags        = merge(local.tags, { Name = local.subnet_group_name })

  lifecycle {
    precondition {
      condition     = length(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone])) >= 2
      error_message = "network.subnet_ids are in ${length(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone]))} AZ (${join(", ", distinct([for subnet in data.aws_subnet.this : subnet.availability_zone]))}). Allowed: subnets in at least 2 AZs."
    }
    precondition {
      condition     = length(distinct([for subnet in data.aws_subnet.this : subnet.vpc_id])) == 1
      error_message = "network.subnet_ids span the VPCs ${jsonencode(distinct([for subnet in data.aws_subnet.this : subnet.vpc_id]))}. Allowed: subnets in one VPC."
    }
  }
}
