resource "aws_neptune_subnet_group" "this" {
  name        = local.cluster_identifier
  description = "Subnets of Neptune cluster ${local.cluster_identifier}"
  subnet_ids  = values(var.network.subnets)
  tags        = local.tags

  lifecycle {
    # A data source postcondition sees only its own instance, so the checks across all subnets sit here.
    precondition {
      condition     = length(distinct([for subnet in data.aws_subnet.this : subnet.vpc_id])) == 1
      error_message = "network.subnets span VPCs ${jsonencode(distinct([for subnet in data.aws_subnet.this : subnet.vpc_id]))}. Allowed: subnets of one VPC."
    }
    precondition {
      condition     = length(local.availability_zones) >= 2
      error_message = "network.subnets cover Availability Zones ${jsonencode(local.availability_zones)}. Allowed: subnets in at least two Availability Zones."
    }
  }
}
