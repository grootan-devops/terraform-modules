resource "aws_lambdacore_network_connector" "this" {
  count = local.own_connector ? 1 : 0

  name          = local.connector_name
  operator_role = one(module.connector_role[*].arn)

  configuration {
    vpc_egress_configuration {
      associated_compute_resource_types = ["WebFunction"]
      network_protocol                  = var.network.ipv6 ? "DualStack" : "IPv4"
      subnet_ids                        = var.network.subnet_ids
      security_group_ids                = var.network.security_group_ids
    }
  }

  lifecycle {
    precondition {
      condition     = length(distinct(data.aws_subnet.this[*].availability_zone)) >= 2
      error_message = "network.subnet_ids must be in at least two zones. Got ${join(", ", distinct(data.aws_subnet.this[*].availability_zone))}."
    }
  }

  depends_on = [module.connector_role]
}
