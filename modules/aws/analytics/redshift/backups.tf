resource "aws_redshift_snapshot_schedule" "this" {
  count = length(local.cluster.backup_schedule) > 0 ? 1 : 0

  identifier  = local.warehouse_name
  description = "Automatic snapshots of the Redshift cluster ${local.warehouse_name}"
  definitions = local.cluster.backup_schedule
  tags        = local.tags
}

resource "aws_redshift_snapshot_schedule_association" "this" {
  count = length(local.cluster.backup_schedule) > 0 ? 1 : 0

  cluster_identifier  = aws_redshift_cluster.this[0].cluster_identifier
  schedule_identifier = aws_redshift_snapshot_schedule.this[0].identifier
}

resource "aws_redshift_snapshot_copy_grant" "this" {
  count = local.cluster.backup_copy != null && var.encryption == "customer_key" ? 1 : 0

  region                   = local.cluster.backup_copy.region
  snapshot_copy_grant_name = local.warehouse_name
  kms_key_id               = local.cluster.backup_copy.kms_key_arn
  tags                     = local.tags
}

resource "aws_redshift_snapshot_copy" "this" {
  count = local.cluster.backup_copy == null ? 0 : 1

  cluster_identifier               = aws_redshift_cluster.this[0].cluster_identifier
  destination_region               = local.cluster.backup_copy.region
  retention_period                 = local.cluster.backup_copy.retention_days
  manual_snapshot_retention_period = local.cluster.backup_copy.manual_snapshot_days
  snapshot_copy_grant_name         = one(aws_redshift_snapshot_copy_grant.this[*].snapshot_copy_grant_name)

  lifecycle {
    precondition {
      condition     = local.cluster.backup_copy.region != local.region
      error_message = "cluster.backup_copy.region must be another Region than ${local.region}, where the cluster is."
    }
  }
}

resource "aws_redshift_cluster_snapshot" "this" {
  for_each = local.is_cluster ? var.snapshots : {}

  cluster_identifier               = aws_redshift_cluster.this[0].cluster_identifier
  snapshot_identifier              = "${local.warehouse_name}-${each.key}"
  manual_snapshot_retention_period = each.value
  tags                             = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_backup_selection" "this" {
  count = var.backup == null ? 0 : 1

  name         = "${substr(local.rendered_name, 0, 39)}-redshift"
  plan_id      = var.backup.plan_id
  iam_role_arn = var.backup.role_arn
  resources    = [local.warehouse.backup_arn]
}
