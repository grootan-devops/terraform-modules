resource "aws_db_instance_role_association" "this" {
  for_each = var.associated_roles

  db_instance_identifier = aws_db_instance.this.identifier
  feature_name           = each.key
  role_arn               = each.value

  depends_on = [aws_db_instance.replica]
}

resource "aws_rds_integration" "this" {
  for_each = var.integrations

  integration_name = "${local.instance_name}-${each.key}"
  source_arn       = aws_db_instance.this.arn
  target_arn       = each.value.target_arn
  data_filter      = each.value.data_filter
  kms_key_id       = var.kms_key_arn
  tags             = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_db_instance.replica, aws_db_instance_automated_backups_replication.this, aws_db_instance_role_association.this, aws_rds_tenant_database.this]
}
