resource "aws_security_group" "this" {
  name        = local.rendered_name
  description = "DocumentDB cluster ${local.cluster_identifier}: TCP ${var.network.port} from the listed client security groups only"
  vpc_id      = var.network.vpc_id
  tags        = local.tags
}

# Keyed by list position so client group IDs that are unknown until apply still plan. Removing an
# entry from the middle of the list replaces the rules after it.
resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = { for index, id in var.network.ingress_security_group_ids : tostring(index) => id }

  security_group_id            = aws_security_group.this.id
  referenced_security_group_id = each.value
  ip_protocol                  = "tcp"
  from_port                    = var.network.port
  to_port                      = var.network.port
  description                  = "DocumentDB clients on TCP ${var.network.port}"
  tags                         = merge(local.tags, { Name = "${local.rendered_name}-ingress-${each.key}" })
}
