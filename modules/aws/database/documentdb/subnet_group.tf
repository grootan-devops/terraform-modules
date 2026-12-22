resource "aws_docdb_subnet_group" "this" {
  name        = local.cluster_identifier
  description = "Subnets of DocumentDB cluster ${local.cluster_identifier}"
  # Read through the checked lookups so the VPC checks run before the subnet group.
  subnet_ids = [for subnet in values(data.aws_subnet.this) : subnet.id]
  tags       = local.tags

  lifecycle {
    precondition {
      condition     = length(distinct([for subnet in values(data.aws_subnet.this) : subnet.availability_zone])) >= 2
      error_message = "network.subnet_ids cover Availability Zones ${jsonencode(distinct([for subnet in values(data.aws_subnet.this) : subnet.availability_zone]))}. Allowed: subnets in at least two Availability Zones (DocumentDB rejects a subnet group in one AZ)."
    }
  }
}
