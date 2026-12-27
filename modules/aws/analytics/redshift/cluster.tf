resource "aws_redshift_subnet_group" "this" {
  count = local.is_cluster ? 1 : 0

  name        = local.warehouse_name
  description = "Subnets of the Redshift cluster ${local.warehouse_name}"
  subnet_ids  = var.subnet_ids
  tags        = local.tags

  lifecycle {
    ignore_changes = [name]

    precondition {
      condition     = length(local.zones) >= local.zones_needed
      error_message = "subnet_ids must be in at least ${local.zones_needed} zones. Got ${join(", ", local.zones)}. Three are needed with cluster.multi_az."
    }
  }
}

resource "aws_redshift_parameter_group" "this" {
  count = local.is_cluster ? 1 : 0

  name        = local.warehouse_name
  family      = "redshift-2.0"
  description = "Parameters of the Redshift cluster ${local.warehouse_name}"
  tags        = local.tags

  dynamic "parameter" {
    for_each = local.cluster_parameters

    content {
      name  = parameter.key
      value = parameter.value
    }
  }

  lifecycle {
    ignore_changes = [name]
  }
}

resource "aws_redshift_cluster" "this" {
  count = local.is_cluster ? 1 : 0

  cluster_identifier                   = local.warehouse_name
  database_name                        = var.database_name
  master_username                      = try(var.master_user.name, null)
  master_password_wo                   = try(jsondecode(local.password).password, local.password)
  master_password_wo_version           = try(var.master_user.password_version, null)
  node_type                            = local.cluster.node_type
  number_of_nodes                      = local.cluster.nodes
  multi_az                             = local.cluster.multi_az
  availability_zone_relocation_enabled = local.cluster.change_zone && !local.cluster.multi_az
  cluster_subnet_group_name            = aws_redshift_subnet_group.this[0].name
  cluster_parameter_group_name         = aws_redshift_parameter_group.this[0].name
  vpc_security_group_ids               = var.security_group_ids
  port                                 = var.port
  enhanced_vpc_routing                 = var.vpc_routing
  publicly_accessible                  = var.public_access
  encrypted                            = true
  kms_key_id                           = var.kms_key_arn
  iam_roles                            = local.all_role_arns
  default_iam_role_arn                 = local.default_role_arn
  automated_snapshot_retention_period  = local.cluster.backup_retention_days
  manual_snapshot_retention_period     = local.cluster.manual_snapshot_days
  preferred_maintenance_window         = local.cluster.maintenance_window
  maintenance_track_name               = var.track
  skip_final_snapshot                  = !local.cluster.final_snapshot
  final_snapshot_identifier            = local.cluster.final_snapshot ? "${local.warehouse_name}-final" : null
  snapshot_identifier                  = try(local.cluster.restore.snapshot_id, null)
  snapshot_arn                         = try(local.cluster.restore.snapshot_arn, null)
  snapshot_cluster_identifier          = try(local.cluster.restore.cluster, null)
  owner_account                        = try(local.cluster.restore.owner_account, null)
  tags                                 = local.tags

  lifecycle {
    ignore_changes = [cluster_identifier, cluster_subnet_group_name, database_name, master_username, owner_account, snapshot_arn, snapshot_cluster_identifier, snapshot_identifier]

    postcondition {
      condition     = self.cluster_identifier == local.warehouse_name
      error_message = "The name of a cluster cannot change, because Terraform would delete it. It is ${self.cluster_identifier}, and you gave ${local.warehouse_name}. Restore a snapshot into a new call of the module instead, see the README."
    }

    postcondition {
      condition     = local.cluster.restore != null || self.database_name == var.database_name
      error_message = "The first database cannot get another name here. It is ${self.database_name}, and you gave ${var.database_name}. Use ALTER DATABASE or make another one with SQL."
    }

    postcondition {
      condition     = var.master_user == null || self.master_username == try(var.master_user.name, null)
      error_message = "The main user of a cluster cannot change. It is ${coalesce(self.master_username, "unknown")}. Take the old name back, and make another user with SQL."
    }
  }

  depends_on = [data.aws_kms_key.this, terraform_data.fixed]
}

resource "aws_redshift_usage_limit" "this" {
  for_each = local.is_cluster ? var.usage_limits : {}

  cluster_identifier = aws_redshift_cluster.this[0].cluster_identifier
  feature_type       = local.usage_types[each.value.type].api
  limit_type         = each.value.type == "concurrency_scaling" ? "time" : "data-scanned"
  amount             = each.value.amount
  period             = each.value.period
  breach_action      = local.usage_actions[each.value.action]
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    precondition {
      condition     = each.value.type != "spectrum" || startswith(local.cluster.node_type, "ra3.")
      error_message = "usage_limits.${each.key}: rg nodes read the data lake themselves, without Spectrum, so this limit works only with ra3 nodes."
    }
  }
}
