resource "aws_db_subnet_group" "this" {
  name        = "${local.instance_name}-sng"
  description = "Subnets of the database ${local.instance_name}"
  subnet_ids  = var.subnet_ids
  tags        = local.tags

  lifecycle {
    ignore_changes = [name]
  }
}

resource "terraform_data" "created" {
  input = { encryption = var.encryption }

  lifecycle {
    ignore_changes = [input]
  }
}

#trivy:ignore:AWS-0177
resource "aws_db_instance" "this" {
  identifier               = local.instance_name
  engine                   = var.replica_of == null ? var.engine : null
  engine_version           = var.engine_version
  engine_lifecycle_support = var.replica_of == null && local.extended_support_exists ? "open-source-rds-extended-support-disabled" : null
  license_model            = local.license_model
  instance_class           = var.instance_class
  db_name                  = var.database_name
  multi_tenant             = local.multi_tenant ? true : null
  character_set_name       = local.character_set
  nchar_character_set_name = local.nchar_set
  timezone                 = local.time_zone
  username                 = var.restore == null && var.master_user != null ? var.master_user.name : null
  password_wo              = var.master_user == null ? null : can(keys(jsondecode(ephemeral.aws_secretsmanager_secret_version.master[0].secret_string))) ? jsondecode(ephemeral.aws_secretsmanager_secret_version.master[0].secret_string).password : ephemeral.aws_secretsmanager_secret_version.master[0].secret_string
  password_wo_version      = var.master_user == null ? null : var.master_user.password_version
  replicate_source_db      = var.replica_of == null ? null : var.replica_of.arn
  replica_mode             = var.replica_of == null ? null : var.replica_of.replica_mode
  snapshot_identifier      = var.restore == null ? null : var.restore.snapshot_id
  tags                     = local.tags

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = var.security_group_ids
  port                   = local.port
  publicly_accessible    = var.public_access
  network_type           = "IPV4"
  multi_az               = var.multi_az
  availability_zone      = var.availability_zone

  allocated_storage     = var.storage.size_gb
  max_allocated_storage = local.max_size_gb
  storage_type          = var.storage.type
  iops                  = local.iops
  storage_throughput    = local.throughput
  dedicated_log_volume  = var.storage.dedicated_log_volume
  storage_encrypted     = true
  kms_key_id            = var.restore == null ? var.kms_key_arn : null

  parameter_group_name                = aws_db_parameter_group.this.name
  option_group_name                   = local.option_group_name
  ca_cert_identifier                  = var.ca_certificate
  iam_database_authentication_enabled = local.iam_login

  domain                 = try(var.domain.directory_id, null)
  domain_iam_role_name   = try(element(split("/", var.domain.role_arn), -1), null)
  domain_fqdn            = try(var.domain.fqdn, null)
  domain_ou              = try(var.domain.ou, null)
  domain_auth_secret_arn = try(var.domain.secret_arn, null)
  domain_dns_ips         = try(var.domain.dns_ips, null)

  backup_retention_period   = var.backup_retention_days
  backup_window             = var.backup_window
  copy_tags_to_snapshot     = true
  deletion_protection       = var.deletion_protection
  delete_automated_backups  = !var.final_snapshot
  skip_final_snapshot       = !var.final_snapshot || var.replica_of != null
  final_snapshot_identifier = var.final_snapshot && var.replica_of == null ? "${local.instance_name}-final" : null

  maintenance_window          = var.maintenance_window
  apply_immediately           = var.updates.immediately
  auto_minor_version_upgrade  = var.updates.auto_minor
  allow_major_version_upgrade = var.updates.allow_major

  database_insights_mode                = local.insights_mode
  performance_insights_enabled          = local.insights_enabled["main"]
  performance_insights_kms_key_id       = local.insights_enabled["main"] ? var.kms_key_arn : null
  performance_insights_retention_period = local.insights_enabled["main"] ? local.insights_retention : null
  monitoring_interval                   = var.enhanced_monitoring.interval_seconds
  monitoring_role_arn                   = local.monitoring_role_arn
  enabled_cloudwatch_logs_exports       = local.log_types

  dynamic "restore_to_point_in_time" {
    for_each = var.restore == null ? [] : var.restore.snapshot_id == null ? [var.restore] : []

    content {
      source_db_instance_identifier            = restore_to_point_in_time.value.source_instance
      source_dbi_resource_id                   = restore_to_point_in_time.value.source_resource_id
      source_db_instance_automated_backups_arn = restore_to_point_in_time.value.automated_backup_arn
      restore_time                             = restore_to_point_in_time.value.time
      use_latest_restorable_time               = restore_to_point_in_time.value.time == null ? true : null
    }
  }

  depends_on = [data.aws_kms_key.this, module.log_group, module.role]

  lifecycle {
    create_before_destroy = true
    ignore_changes = [
      availability_zone,
      character_set_name,
      db_name,
      engine,
      engine_lifecycle_support,
      identifier,
      kms_key_id,
      nchar_character_set_name,
      restore_to_point_in_time,
      snapshot_identifier,
      storage_encrypted,
      timezone,
      username,
    ]

    precondition {
      condition     = local.backup_minutes == null ? true : local.backup_minutes.length >= 30
      error_message = "backup_window must be at least 30 minutes long. Got \"${coalesce(var.backup_window, "null")}\"."
    }

    precondition {
      condition     = local.maintenance_minutes == null ? true : local.maintenance_minutes.length >= 30
      error_message = "maintenance_window must be at least 30 minutes long. Got \"${coalesce(var.maintenance_window, "null")}\"."
    }

    precondition {
      condition     = !local.windows_overlap
      error_message = "backup_window \"${coalesce(var.backup_window, "null")}\" and maintenance_window \"${coalesce(var.maintenance_window, "null")}\" must not overlap."
    }

    precondition {
      condition     = var.replica_of == null || var.encryption == "customer_key" ? true : split(":", var.replica_of.arn)[3] == data.aws_region.current.region
      error_message = "replica_of is in another Region. AWS then needs a KMS key of yours in this Region: use encryption = \"customer_key\"."
    }

    precondition {
      condition     = var.replica_of == null || local.family != "db2" ? true : split(":", var.replica_of.arn)[3] != data.aws_region.current.region
      error_message = "replica_of must be in another Region for Db2. The provider does not send the parameter group for a replica in the same Region, and a Db2 replica needs it."
    }

    postcondition {
      condition     = self.identifier == local.instance_name
      error_message = "The database is ${self.identifier} in AWS, but the inputs give ${local.instance_name}. Set instance_name = \"${self.identifier}\" to keep the name. To rename it, use aws rds modify-db-instance --new-db-instance-identifier first, see the README."
    }

    postcondition {
      condition     = self.engine == var.engine
      error_message = "The database ${local.instance_name} runs with ${self.engine}, not with ${var.engine}. The engine can never change here. Set it back, or make a new database with another name. The README says how to change an edition or make a CDB."
    }

    postcondition {
      condition     = self.storage_encrypted
      error_message = "The database ${local.instance_name} is not encrypted, because its snapshot is not. Delete it, copy the snapshot with a key (aws rds copy-db-snapshot --kms-key-id), and restore the copy."
    }

    postcondition {
      condition     = var.encryption == "aws_key" || self.kms_key_id == var.kms_key_arn
      error_message = "The database ${local.instance_name} uses the KMS key ${coalesce(self.kms_key_id, "none")}. The key can never change. Set encryption and kms_key_arn back. The README says how to move to another key."
    }

    postcondition {
      condition     = var.encryption == "customer_key" || terraform_data.created.output.encryption == "aws_key"
      error_message = "The database ${local.instance_name} was made with encryption = \"customer_key\" and uses the KMS key ${coalesce(self.kms_key_id, "none")}. The key can never change. Set encryption = \"customer_key\" and this key as kms_key_arn."
    }

    postcondition {
      condition     = var.master_user == null || local.multi_tenant && try(length(self.username), 0) == 0 ? true : local.open_source ? self.username == var.master_user.name : try(lower(self.username) == lower(var.master_user.name), false)
      error_message = "The main user of the database ${local.instance_name} is ${coalesce(self.username, "unknown")}, not ${try(var.master_user.name, "null")}. Its name can never change. Set master_user.name to the first one."
    }

    postcondition {
      condition     = var.database_name == null || local.multi_tenant && try(length(self.db_name), 0) == 0 ? true : local.open_source ? self.db_name == var.database_name : try(lower(self.db_name) == lower(var.database_name), false)
      error_message = "The database ${local.instance_name} was made with the database_name ${coalesce(self.db_name, "null")}. It can never change. Set it back, and make more databases with SQL."
    }

    postcondition {
      condition     = local.multi_tenant || (local.character_set == null || self.character_set_name == local.character_set || endswith(var.engine, "-cdb") && self.character_set_name == "AL32UTF8") && (local.nchar_set == null || self.nchar_character_set_name == local.nchar_set)
      error_message = "The database ${local.instance_name} was made with the character set or collation ${coalesce(self.character_set_name, "null")}, national ${coalesce(self.nchar_character_set_name, "null")}. It can never change. Set it back, or make a new database and move the data."
    }

    postcondition {
      condition     = local.time_zone == null || self.timezone == local.time_zone
      error_message = "The database ${local.instance_name} was made with the time zone ${coalesce(self.timezone, "null")}. It can never change. Set it back, or make a new database and move the data."
    }

    postcondition {
      condition     = local.family != "oracle" || var.replica_of != null || !coalesce(self.multi_tenant, false) || local.multi_tenant
      error_message = "The database ${local.instance_name} is multi-tenant, and that can never go back. Set oracle.multi_tenant = true."
    }

    postcondition {
      condition     = var.availability_zone == null || self.availability_zone == var.availability_zone
      error_message = "The database ${local.instance_name} is in the zone ${coalesce(self.availability_zone, "unknown")} and cannot move to ${coalesce(var.availability_zone, "null")}. Set availability_zone to the first one, or leave it out."
    }

    postcondition {
      condition     = startswith("${self.engine_version_actual}.", "${local.major_version}.") || var.updates.allow_major
      error_message = "The database ${local.instance_name} runs with version ${self.engine_version_actual}, and engine_version is ${var.engine_version}, another major version. If AWS made the upgrade, set engine_version to it. To upgrade, read \"Upgrades\" in the README and set updates.allow_major = true."
    }

    postcondition {
      condition     = length(var.replicas) == 0 || startswith("${self.engine_version_actual}.", "${var.engine_version}.") || contains(["oracle", "sqlserver"], local.family) || var.engine == "postgres" && !startswith("${self.engine_version_actual}.", "${local.major_version}.")
      error_message = "The database ${local.instance_name} runs with version ${self.engine_version_actual}. AWS wants ${var.engine_version} on the replicas first, which Terraform cannot do in this order. Remove replicas, apply, change engine_version, apply, and add them again. Only a major version of postgres, Oracle and SQL Server work in one step."
    }
  }
}

check "extended_support" {
  assert {
    condition     = var.replica_of != null || !local.extended_support_exists || aws_db_instance.this.engine_lifecycle_support == "open-source-rds-extended-support-disabled"
    error_message = "The database ${local.instance_name} is in RDS Extended Support, which costs money when its version is old. The provider can turn it off only for a new database: aws rds modify-db-instance --db-instance-identifier ${local.instance_name} --engine-lifecycle-support open-source-rds-extended-support-disabled"
  }
}

resource "aws_rds_tenant_database" "this" {
  for_each = local.tenant_databases

  db_instance_identifier          = aws_db_instance.this.identifier
  tenant_db_name                  = each.value.name
  master_username                 = each.value.master_user.name
  master_user_password_wo         = can(keys(jsondecode(ephemeral.aws_secretsmanager_secret_version.tenant[each.key].secret_string))) ? jsondecode(ephemeral.aws_secretsmanager_secret_version.tenant[each.key].secret_string).password : ephemeral.aws_secretsmanager_secret_version.tenant[each.key].secret_string
  master_user_password_wo_version = each.value.master_user.password_version
  character_set_name              = each.value.character_set
  nchar_character_set_name        = each.value.national_character_set
  skip_final_snapshot             = !var.final_snapshot
  final_snapshot_identifier       = var.final_snapshot ? "${local.instance_name}-${each.key}-final" : null
  tags                            = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
