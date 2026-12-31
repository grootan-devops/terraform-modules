resource "terraform_data" "created" {
  input = { encryption = var.encryption, engine_version = var.engine_version }

  lifecycle {
    ignore_changes = [input]
  }
}

#trivy:ignore:AWS-0343
resource "aws_rds_cluster" "this" {
  cluster_identifier = local.cluster_name
  engine             = var.engine
  engine_version     = var.global == null ? var.engine_version : terraform_data.created.output.engine_version
  engine_mode        = var.limitless == null ? "provisioned" : ""
  database_name      = var.database_name
  port               = coalesce(var.port, local.is_mysql ? 3306 : 5432)
  tags               = local.tags

  master_username            = try(var.master_user.name, null)
  master_password_wo         = try(jsondecode(local.password).password, local.password)
  master_password_wo_version = try(var.master_user.password_version, null)

  db_subnet_group_name            = aws_db_subnet_group.this.name
  vpc_security_group_ids          = var.security_group_ids
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.this.name
  network_type                    = "IPV4"
  storage_encrypted               = true
  kms_key_id                      = local.key_arn
  storage_type                    = coalesce(var.io_optimized, var.limitless != null) ? "aurora-iopt1" : "aurora"
  cluster_scalability_type        = var.limitless == null ? null : "limitless"

  iam_database_authentication_enabled = var.iam_login
  enable_http_endpoint                = var.data_api
  enable_global_write_forwarding      = try(var.global.write_forwarding, false)
  global_cluster_identifier           = var.global == null ? null : var.global.create ? aws_rds_global_cluster.this[0].id : var.global.id
  source_region                       = try(var.global.primary_region, null)

  snapshot_identifier       = try(var.restore.snapshot_id, null)
  backup_retention_period   = var.backup_retention_days
  preferred_backup_window   = var.backup_window
  copy_tags_to_snapshot     = true
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = !var.final_snapshot
  final_snapshot_identifier = var.final_snapshot ? "${local.cluster_name}-final-${substr(terraform_data.created.id, 0, 8)}" : null

  preferred_maintenance_window = var.maintenance_window
  auto_minor_version_upgrade   = var.updates.auto_minor
  allow_major_version_upgrade  = var.updates.allow_major
  apply_immediately            = var.updates.immediately
  engine_lifecycle_support     = "open-source-rds-extended-support-disabled"

  database_insights_mode                = var.insights == "advanced" ? "advanced" : "standard"
  performance_insights_enabled          = var.insights != "off"
  performance_insights_retention_period = var.insights == "off" ? null : var.insights == "advanced" ? 465 : var.limitless == null ? 7 : 31
  performance_insights_kms_key_id       = var.insights == "off" ? null : local.key_arn
  monitoring_interval                   = var.limitless == null ? null : local.monitoring_seconds
  monitoring_role_arn                   = var.limitless == null ? null : local.monitoring_role
  enabled_cloudwatch_logs_exports       = [for type in keys(module.log_group) : type if contains(local.log_types, type)]

  dynamic "serverlessv2_scaling_configuration" {
    for_each = local.has_serverless && var.limitless == null ? [local.serverless] : []

    content {
      min_capacity             = serverlessv2_scaling_configuration.value.min_capacity
      max_capacity             = serverlessv2_scaling_configuration.value.max_capacity
      seconds_until_auto_pause = local.pause_after
    }
  }

  dynamic "restore_to_point_in_time" {
    for_each = try(var.restore.source_cluster_id, null) == null ? [] : [var.restore]

    content {
      source_cluster_identifier  = restore_to_point_in_time.value.source_cluster_id
      restore_type               = restore_to_point_in_time.value.clone ? "copy-on-write" : "full-copy"
      restore_to_time            = restore_to_point_in_time.value.time
      use_latest_restorable_time = restore_to_point_in_time.value.time == null ? true : null
    }
  }

  lifecycle {
    create_before_destroy = true

    ignore_changes = [
      cluster_identifier,
      cluster_scalability_type,
      database_name,
      db_subnet_group_name,
      engine,
      engine_lifecycle_support,
      global_cluster_identifier,
      kms_key_id,
      master_username,
      replication_source_identifier,
      restore_to_point_in_time,
      snapshot_identifier,
      source_region,
      storage_encrypted,
    ]

    precondition {
      condition     = try(var.global.primary_region, null) != local.region
      error_message = "global.primary_region is ${local.region}, the Region of this call. A global database has only one cluster in a Region: call the module with the provider of another Region."
    }

    precondition {
      condition     = length(local.not_with_limitless) == 0
      error_message = "limitless does not work with ${join(", ", local.not_with_limitless)}. Leave these inputs out. AWS manages the instances itself, and needs I/O-Optimized, insights, Enhanced Monitoring and the PostgreSQL log."
    }

    precondition {
      condition     = alltrue([for label in concat(keys(local.instances), keys(var.endpoints), keys(var.integrations)) : length("${local.cluster_name}-${label}") <= 63])
      error_message = "<cluster name>-<label> must be at most 63 characters for every label in instances, endpoints and integrations. Set a shorter cluster_name or shorter labels."
    }

    postcondition {
      condition     = self.cluster_identifier == local.cluster_name
      error_message = "The cluster is ${self.cluster_identifier} in AWS, but the inputs give ${local.cluster_name}. Another name needs a new, empty cluster. Set cluster_name = \"${self.cluster_identifier}\" to keep this one."
    }

    postcondition {
      condition     = (self.cluster_scalability_type == "limitless") == (var.limitless != null)
      error_message = "The cluster ${self.cluster_identifier} is ${self.cluster_scalability_type == "limitless" ? "" : "not "}a Limitless Database, and AWS can never change that. ${self.cluster_scalability_type == "limitless" ? "Set limitless again" : "Leave limitless out"}, or make a new, empty cluster with another cluster_name."
    }

    postcondition {
      condition     = self.engine == var.engine
      error_message = "The cluster is ${self.engine} in AWS and cannot become ${var.engine}. Make a second cluster and move the data."
    }

    postcondition {
      condition     = var.database_name == null || self.database_name == var.database_name
      error_message = "The first database is \"${coalesce(self.database_name, "none")}\" and cannot change to \"${coalesce(var.database_name, "none")}\". Keep the old value, and make other databases with SQL."
    }

    postcondition {
      condition     = var.master_user == null || self.master_username == try(var.master_user.name, "")
      error_message = "The main user is \"${coalesce(self.master_username, "none")}\" and cannot change to \"${try(var.master_user.name, "none")}\". Keep the old name, and make other users with SQL."
    }

    postcondition {
      condition     = self.storage_encrypted && terraform_data.created.output.encryption == var.encryption && (local.key_arn == null || self.kms_key_id == local.key_arn)
      error_message = "The key of a running cluster cannot change. AWS has ${coalesce(self.kms_key_id, "no key")}, made with encryption = \"${terraform_data.created.output.encryption}\". Keep these, or restore a snapshot into a new cluster with the other key."
    }

    postcondition {
      condition     = startswith(self.engine_version_actual, "${local.major_version}.") || var.updates.allow_major
      error_message = "The cluster runs ${self.engine_version_actual}, and engine_version is ${var.engine_version}: another major version. If AWS already has the newer one, set engine_version to it. To upgrade, read \"Upgrades\" in the README and set updates.allow_major = true. There is no way back."
    }
  }
}

#trivy:ignore:AWS-0133
resource "aws_rds_cluster_instance" "this" {
  for_each = var.limitless == null ? local.instances : {}

  identifier                   = local.instance_names[each.key]
  cluster_identifier           = aws_rds_cluster.this.id
  engine                       = aws_rds_cluster.this.engine
  instance_class               = local.instance_classes[each.key]
  promotion_tier               = each.value.promotion_tier
  availability_zone            = each.value.availability_zone
  db_subnet_group_name         = aws_rds_cluster.this.db_subnet_group_name
  publicly_accessible          = var.public_access
  preferred_maintenance_window = var.maintenance_window
  auto_minor_version_upgrade   = var.updates.auto_minor
  apply_immediately            = var.updates.immediately
  copy_tags_to_snapshot        = true
  monitoring_interval          = local.monitoring_seconds
  monitoring_role_arn          = local.monitoring_role
  tags                         = merge(local.tags, { Name = local.instance_names[each.key] })
}

check "extended_support" {
  assert {
    condition     = aws_rds_cluster.this.engine_lifecycle_support == "open-source-rds-extended-support-disabled"
    error_message = "The cluster ${local.cluster_name} is in RDS Extended Support, which costs money when its version is old. The provider cannot turn it off after a restore: aws rds modify-db-cluster --db-cluster-identifier ${local.cluster_name} --engine-lifecycle-support open-source-rds-extended-support-disabled"
  }
}

check "global_member" {
  assert {
    condition     = !local.joins || !local.cluster_is_there || aws_rds_cluster.this.global_cluster_identifier != ""
    error_message = "The cluster ${local.cluster_name} is not in a global database any more. It gets no new data from the primary, and AWS cannot add it again. Make a new cluster with another cluster_name."
  }
}
