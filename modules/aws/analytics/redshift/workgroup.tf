resource "aws_redshiftserverless_workgroup" "this" {
  workgroup_name       = local.rendered_name
  namespace_name       = aws_redshiftserverless_namespace.this.namespace_name
  base_capacity        = var.workgroup.base_capacity
  max_capacity         = var.workgroup.max_capacity
  port                 = var.workgroup.port
  publicly_accessible  = var.workgroup.publicly_accessible
  enhanced_vpc_routing = var.workgroup.enhanced_vpc_routing
  subnet_ids           = var.workgroup.subnet_ids
  security_group_ids   = var.workgroup.security_group_ids

  tags = merge(local.tags, { Name = local.rendered_name })
}
