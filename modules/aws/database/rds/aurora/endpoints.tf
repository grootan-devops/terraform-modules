resource "aws_rds_cluster_endpoint" "this" {
  for_each = var.endpoints

  cluster_identifier          = aws_rds_cluster.this.id
  cluster_endpoint_identifier = "${local.cluster_name}-${each.key}"
  custom_endpoint_type        = upper(each.value.type)
  static_members              = length(each.value.instances) == 0 ? null : [for label in each.value.instances : aws_rds_cluster_instance.this[label].identifier]
  excluded_members            = length(each.value.excluded_instances) == 0 ? null : [for label in each.value.excluded_instances : aws_rds_cluster_instance.this[label].identifier]
  tags                        = merge(local.tags, { Name = "${local.cluster_name}-${each.key}" })

  depends_on = [aws_rds_cluster_instance.this]
}
