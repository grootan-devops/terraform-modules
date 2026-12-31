resource "aws_rds_cluster_role_association" "this" {
  for_each = var.associated_roles

  db_cluster_identifier = aws_rds_cluster.this.id
  feature_name          = local.is_mysql ? null : each.key
  role_arn              = each.value
}

resource "aws_rds_cluster_activity_stream" "this" {
  count = var.activity_stream == null ? 0 : 1

  resource_arn = aws_rds_cluster.this.arn
  mode         = var.activity_stream
  kms_key_id   = data.aws_kms_key.this[0].id

  lifecycle {
    ignore_changes = [kms_key_id]
  }

  depends_on = [aws_rds_cluster_endpoint.this, aws_rds_cluster_instance.this, aws_rds_cluster_role_association.this]
}

resource "aws_rds_integration" "this" {
  for_each = var.integrations

  integration_name              = "${local.cluster_name}-${each.key}"
  source_arn                    = aws_rds_cluster.this.arn
  target_arn                    = each.value.target_arn
  data_filter                   = coalesce(each.value.data_filter, "include: *.*")
  kms_key_id                    = local.key_arn
  additional_encryption_context = var.encryption == "customer_key" ? { aurora-cluster = local.cluster_name } : null
  tags                          = merge(local.tags, { Name = "${local.cluster_name}-${each.key}" })

  lifecycle {
    ignore_changes = [kms_key_id]

    precondition {
      condition     = split(":", each.value.target_arn)[3] == local.region
      error_message = "integrations.${each.key}.target_arn must be in ${local.region}, like the cluster. Got ${each.value.target_arn}."
    }
  }

  depends_on = [aws_rds_cluster_activity_stream.this, aws_rds_cluster_instance.this]
}
