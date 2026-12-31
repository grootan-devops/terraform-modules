resource "aws_db_instance" "replica" {
  for_each = var.replicas

  identifier          = local.replica_names[each.key]
  replicate_source_db = aws_db_instance.this.identifier
  replica_mode        = each.value.replica_mode
  instance_class      = coalesce(each.value.instance_class, var.instance_class)
  multi_az            = each.value.multi_az
  availability_zone   = each.value.availability_zone
  deletion_protection = each.value.deletion_protection
  tags                = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  vpc_security_group_ids = var.security_group_ids
  port                   = local.port
  publicly_accessible    = var.public_access
  network_type           = "IPV4"

  allocated_storage     = var.storage.size_gb
  max_allocated_storage = local.max_size_gb
  storage_type          = var.storage.type
  iops                  = local.iops
  storage_throughput    = local.throughput
  dedicated_log_volume  = var.storage.dedicated_log_volume
  storage_encrypted     = true

  parameter_group_name                = aws_db_parameter_group.this.name
  option_group_name                   = local.mysql_like ? local.option_group_name : null
  ca_cert_identifier                  = var.ca_certificate
  iam_database_authentication_enabled = local.iam_login

  domain                 = try(var.domain.directory_id, null)
  domain_iam_role_name   = try(element(split("/", var.domain.role_arn), -1), null)
  domain_fqdn            = try(var.domain.fqdn, null)
  domain_ou              = try(var.domain.ou, null)
  domain_auth_secret_arn = try(var.domain.secret_arn, null)
  domain_dns_ips         = try(var.domain.dns_ips, null)

  backup_retention_period = 0
  copy_tags_to_snapshot   = true
  skip_final_snapshot     = true

  maintenance_window          = var.maintenance_window
  apply_immediately           = var.updates.immediately
  auto_minor_version_upgrade  = var.updates.auto_minor
  allow_major_version_upgrade = var.updates.allow_major

  database_insights_mode                = local.insights_mode
  performance_insights_enabled          = local.insights_enabled["replica/${each.key}"]
  performance_insights_kms_key_id       = local.insights_enabled["replica/${each.key}"] ? var.kms_key_arn : null
  performance_insights_retention_period = local.insights_enabled["replica/${each.key}"] ? local.insights_retention : null
  monitoring_interval                   = var.enhanced_monitoring.interval_seconds
  monitoring_role_arn                   = local.monitoring_role_arn
  enabled_cloudwatch_logs_exports       = local.log_types

  depends_on = [module.log_group, module.role, aws_rds_tenant_database.this]

  lifecycle {
    ignore_changes = [identifier, replicate_source_db]

    postcondition {
      condition     = self.identifier == local.replica_names[each.key]
      error_message = "The replica is ${self.identifier} in AWS, but the inputs give ${local.replica_names[each.key]}. Set instance_name back, or rename the replica too with aws rds modify-db-instance --new-db-instance-identifier, see the README."
    }

    postcondition {
      condition     = try(length(self.replicate_source_db) > 0, false)
      error_message = "The replica ${self.identifier} is no replica any more: somebody promoted it. Take it out of the state (terraform state rm) and out of replicas."
    }
  }
}
