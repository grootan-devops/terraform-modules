resource "aws_db_proxy_endpoint" "this" {
  for_each = var.endpoints

  db_proxy_name          = aws_db_proxy.this.name
  db_proxy_endpoint_name = "${local.rendered_name}-${each.key}"
  vpc_subnet_ids         = local.subnet_ids
  vpc_security_group_ids = var.network.security_group_ids
  target_role            = each.value.target_role

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    replace_triggered_by = [aws_db_proxy.this.id]

    precondition {
      condition     = one(data.aws_rds_cluster.target[*].engine) == "aurora-postgresql"
      error_message = "endpoints need an Aurora PostgreSQL cluster target (CreateDBProxyEndpoint). target ${var.target.arn} has engine ${coalesce(one(data.aws_rds_cluster.target[*].engine), one(data.aws_db_instance.target[*].engine), "unknown")}."
    }
  }
}
