resource "aws_neptune_subnet_group" "this" {
  name        = local.cluster_name
  description = "Subnets of the Neptune cluster ${local.cluster_name}"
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

#trivy:ignore:AWS-0075
resource "aws_neptune_cluster" "this" {
  cluster_identifier                    = local.cluster_name
  engine                                = "neptune"
  engine_version                        = var.engine_version
  allow_major_version_upgrade           = var.updates.allow_major
  apply_immediately                     = true
  neptune_cluster_parameter_group_name  = aws_neptune_cluster_parameter_group.this.name
  neptune_instance_parameter_group_name = aws_neptune_parameter_group.this.name
  neptune_subnet_group_name             = aws_neptune_subnet_group.this.name
  vpc_security_group_ids                = var.security_group_ids
  network_type                          = "IPV4"
  port                                  = var.port
  storage_encrypted                     = true
  kms_key_arn                           = var.kms_key_arn
  storage_type                          = var.io_optimized ? "iopt1" : "standard"
  iam_database_authentication_enabled   = var.iam_login
  iam_roles                             = values(var.associated_roles)
  enable_cloudwatch_logs_exports        = [for type in ["audit", "slowquery"] : type if contains(local.log_types, type)]
  backup_retention_period               = var.backup_retention_days
  preferred_backup_window               = var.backup_window
  preferred_maintenance_window          = var.maintenance_window
  copy_tags_to_snapshot                 = true
  deletion_protection                   = var.deletion_protection
  skip_final_snapshot                   = !var.final_snapshot
  final_snapshot_identifier             = var.final_snapshot ? "${local.cluster_name}-final" : null
  snapshot_identifier                   = try(var.restore.snapshot_id, null)
  global_cluster_identifier             = var.global.id
  tags                                  = local.tags

  dynamic "serverless_v2_scaling_configuration" {
    for_each = local.serverless

    content {
      min_capacity = serverless_v2_scaling_configuration.value.min_capacity
      max_capacity = serverless_v2_scaling_configuration.value.max_capacity
    }
  }

  lifecycle {
    ignore_changes = [cluster_identifier, global_cluster_identifier, kms_key_arn, port, replication_source_identifier, snapshot_identifier, storage_encrypted]

    precondition {
      condition     = !(var.logs.create && data.aws_partition.current.partition == "aws-cn")
      error_message = "logs.create must be false in China: Neptune cannot send logs to CloudWatch there."
    }

    precondition {
      condition     = length(var.analytics_graphs) == 0 || data.aws_partition.current.partition == "aws"
      error_message = "analytics_graphs work only in the commercial Regions. Got partition ${data.aws_partition.current.partition}."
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
      condition     = self.storage_encrypted
      error_message = "The cluster ${self.cluster_identifier} is not encrypted, because its snapshot is not. Delete the cluster and restore the snapshot with encryption = \"customer_key\"."
    }

    postcondition {
      condition     = var.encryption == "aws_key" || self.kms_key_arn == var.kms_key_arn
      error_message = "The key of a cluster cannot change. It is ${self.kms_key_arn}, and you gave ${coalesce(var.kms_key_arn, "none")}. Restore a snapshot into a new call of the module instead, see the README."
    }
  }

  depends_on = [data.aws_kms_key.this, module.log_group, terraform_data.encryption]
}

resource "aws_neptune_cluster_instance" "this" {
  for_each = var.instances

  identifier                   = "${local.cluster_name}-${each.key}"
  cluster_identifier           = aws_neptune_cluster.this.id
  engine                       = "neptune"
  instance_class               = local.instance_classes[each.key]
  promotion_tier               = each.value.promotion_tier
  availability_zone            = local.instance_zones[each.key]
  neptune_subnet_group_name    = aws_neptune_subnet_group.this.name
  neptune_parameter_group_name = aws_neptune_parameter_group.this.name
  port                         = var.port
  publicly_accessible          = var.public_access
  auto_minor_version_upgrade   = var.updates.auto_minor
  preferred_maintenance_window = var.maintenance_window
  apply_immediately            = var.updates.immediately
  tags                         = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    ignore_changes = [availability_zone]
  }
}

resource "aws_neptune_cluster_endpoint" "this" {
  for_each = var.endpoints

  cluster_identifier          = aws_neptune_cluster.this.id
  cluster_endpoint_identifier = "${local.cluster_name}-${each.key}"
  endpoint_type               = upper(each.value.type)
  static_members              = each.value.instances == null ? null : [for label in each.value.instances : aws_neptune_cluster_instance.this[label].identifier]
  excluded_members            = each.value.excluded_instances == null ? null : [for label in each.value.excluded_instances : aws_neptune_cluster_instance.this[label].identifier]
  tags                        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_neptune_cluster_instance.this]
}
