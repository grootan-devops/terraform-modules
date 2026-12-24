resource "aws_db_proxy_endpoint" "this" {
  for_each = var.endpoints

  db_proxy_name          = aws_db_proxy.this.name
  db_proxy_endpoint_name = "${local.proxy_name}-${each.key}"
  target_role            = upper(each.value.role)
  vpc_subnet_ids         = coalesce(each.value.subnet_ids, var.subnet_ids)
  vpc_security_group_ids = coalesce(each.value.security_group_ids, var.security_group_ids)
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    replace_triggered_by = [aws_db_proxy.this.arn]
  }

  depends_on = [aws_db_proxy_target.this]
}
