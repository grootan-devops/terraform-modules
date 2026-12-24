resource "aws_docdb_subnet_group" "this" {
  name        = local.cluster_name
  description = "Subnets of the DocumentDB cluster ${local.cluster_name}"
  subnet_ids  = var.subnet_ids
  tags        = local.tags

  lifecycle {
    precondition {
      condition     = length(distinct(data.aws_subnet.this[*].availability_zone)) >= 2
      error_message = "subnet_ids must be in at least two zones. Got ${join(", ", distinct(data.aws_subnet.this[*].availability_zone))}."
    }
  }
}

resource "terraform_data" "encryption" {
  input = var.encryption

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.input == var.encryption
      error_message = "encryption of a cluster cannot change. It was made with ${self.input}, and you gave ${var.encryption}. Restore a snapshot into a new call of the module instead, see the README."
    }
  }
}

#trivy:ignore:AWS-0020
resource "aws_docdb_cluster" "this" {
  cluster_identifier              = local.cluster_name
  engine                          = "docdb"
  engine_version                  = var.engine_version
  allow_major_version_upgrade     = var.updates.allow_major
  apply_immediately               = var.updates.immediately
  db_cluster_parameter_group_name = aws_docdb_cluster_parameter_group.this.name
  db_subnet_group_name            = aws_docdb_subnet_group.this.name
  vpc_security_group_ids          = var.security_group_ids
  network_type                    = var.ip_type == "dualstack" ? "DUAL" : "IPV4"
  port                            = var.port
  master_username                 = try(var.master_user.name, null)
  master_password_wo              = try(jsondecode(local.password).password, local.password)
  master_password_wo_version      = try(var.master_user.password_version, null)
  storage_encrypted               = true
  kms_key_id                      = var.kms_key_arn
  storage_type                    = var.io_optimized ? "iopt1" : "standard"
  enabled_cloudwatch_logs_exports = [for type in ["audit", "profiler"] : type if contains(local.log_types, type)]
  backup_retention_period         = var.backup_retention_days
  preferred_backup_window         = var.backup_window
  preferred_maintenance_window    = var.maintenance_window
  deletion_protection             = var.deletion_protection
  skip_final_snapshot             = !var.final_snapshot
  final_snapshot_identifier       = var.final_snapshot ? "${local.cluster_name}-final" : null
  snapshot_identifier             = try(var.restore.snapshot_id, null)
  global_cluster_identifier       = var.global.id
  tags                            = local.tags

  dynamic "serverless_v2_scaling_configuration" {
    for_each = local.serverless

    content {
      min_capacity = serverless_v2_scaling_configuration.value.min_capacity
      max_capacity = serverless_v2_scaling_configuration.value.max_capacity
    }
  }

  dynamic "restore_to_point_in_time" {
    for_each = try(var.restore.source_cluster, null) == null ? [] : [var.restore]

    content {
      source_cluster_identifier  = restore_to_point_in_time.value.source_cluster
      restore_type               = restore_to_point_in_time.value.clone ? "copy-on-write" : "full-copy"
      restore_to_time            = restore_to_point_in_time.value.time
      use_latest_restorable_time = restore_to_point_in_time.value.time == null ? true : null
    }
  }

  lifecycle {
    ignore_changes = [cluster_identifier, global_cluster_identifier, kms_key_id, master_username, port, restore_to_point_in_time, snapshot_identifier, storage_encrypted]

    precondition {
      condition     = !(var.global.create || var.global.id != null) || data.aws_partition.current.partition != "aws-cn"
      error_message = "A global cluster does not work in China."
    }

    postcondition {
      condition     = self.cluster_identifier == local.cluster_name
      error_message = "The name of a cluster cannot change. It is ${self.cluster_identifier}, and you gave ${local.cluster_name}. Restore a snapshot into a new call of the module instead, see the README."
    }

    postcondition {
      condition     = self.port == var.port
      error_message = "port of a cluster cannot change. It is ${self.port}, and you gave ${var.port}. Restore a snapshot into a new call of the module instead, see the README."
    }

    postcondition {
      condition     = var.master_user == null || self.master_username == try(var.master_user.name, null)
      error_message = "The main user of a cluster cannot change. It is ${self.master_username}. Make another user in the database instead."
    }

    postcondition {
      condition     = self.storage_encrypted
      error_message = "The cluster ${self.cluster_identifier} is not encrypted, because its snapshot is not. Delete the cluster and restore the snapshot with encryption = \"customer_key\"."
    }

    postcondition {
      condition     = var.encryption == "aws_key" || self.kms_key_id == var.kms_key_arn
      error_message = "The key of a cluster cannot change. It is ${self.kms_key_id}, and you gave ${coalesce(var.kms_key_arn, "none")}. Restore a snapshot into a new call of the module instead, see the README."
    }
  }

  depends_on = [data.aws_kms_key.this, module.log_group, terraform_data.encryption]
}

resource "aws_docdb_cluster_instance" "this" {
  for_each = var.instances

  identifier                      = "${local.cluster_name}-${each.key}"
  cluster_identifier              = aws_docdb_cluster.this.cluster_identifier
  engine                          = "docdb"
  instance_class                  = local.instance_classes[each.key]
  promotion_tier                  = each.value.promotion_tier
  availability_zone               = local.instance_zones[each.key]
  ca_cert_identifier              = var.ca_certificate
  preferred_maintenance_window    = var.maintenance_window
  apply_immediately               = var.updates.immediately
  copy_tags_to_snapshot           = true
  enable_performance_insights     = var.performance_insights
  performance_insights_kms_key_id = var.performance_insights ? var.kms_key_arn : null
  tags                            = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    ignore_changes = [availability_zone]
  }
}

resource "aws_docdb_cluster_snapshot" "this" {
  for_each = var.snapshots

  db_cluster_identifier          = aws_docdb_cluster.this.cluster_identifier
  db_cluster_snapshot_identifier = "${local.cluster_name}-${each.key}"

  depends_on = [aws_docdb_cluster_instance.this]
}
