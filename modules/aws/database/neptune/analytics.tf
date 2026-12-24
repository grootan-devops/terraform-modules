resource "aws_neptunegraph_private_graph_endpoint" "analytics" {
  for_each = local.analytics_endpoints

  graph_identifier       = each.value.id
  vpc_id                 = data.aws_subnet.analytics[each.key].vpc_id
  subnet_ids             = coalesce(each.value.subnet_ids, var.subnet_ids)
  vpc_security_group_ids = coalesce(each.value.security_group_ids, var.security_group_ids)

  lifecycle {
    ignore_changes = [vpc_id]
  }
}

module "analytics_import_role" {
  source = "../../security/iam/role"
  count  = var.analytics_import == null ? 0 : 1

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-neptune-analytics-import-${aws_neptune_subnet_group.this.region}"
  description              = "Lets Neptune Analytics read the files for the graphs of ${local.cluster_name}."
  tags                     = var.tags
  trusted_services         = ["neptune-graph.amazonaws.com"]
  managed_policy_arns      = var.analytics_import.managed_policy_arns
  permissions_boundary_arn = var.analytics_import.permissions_boundary_arn

  inline_policies = {
    import-graphs = { json = jsonencode({ Version = "2012-10-17", Statement = local.analytics_import_statements }) }
  }
}
