resource "aws_redshiftserverless_namespace" "this" {
  count = local.is_cluster ? 0 : 1

  namespace_name                 = local.warehouse_name
  db_name                        = var.database_name
  admin_username                 = try(var.master_user.name, null)
  admin_user_password_wo         = try(jsondecode(local.password).password, local.password)
  admin_user_password_wo_version = try(var.master_user.password_version, null)
  kms_key_id                     = var.kms_key_arn
  iam_roles                      = local.all_role_arns
  default_iam_role_arn           = local.default_role_arn
  log_exports                    = local.log_types
  tags                           = local.tags

  lifecycle {
    ignore_changes = [admin_username, db_name, namespace_name]

    postcondition {
      condition     = self.namespace_name == local.warehouse_name
      error_message = "The name of a warehouse cannot change, because AWS would delete it with its data. It is ${self.namespace_name}, and you gave ${local.warehouse_name}. Make another module call and copy the data, see the README."
    }

    postcondition {
      condition     = self.db_name == var.database_name
      error_message = "The first database cannot get another name, because AWS would delete the warehouse with its data. It is ${self.db_name}, and you gave ${var.database_name}. Use ALTER DATABASE or make another one with SQL."
    }

    postcondition {
      condition     = nonsensitive(self.admin_username) == try(var.master_user.name, null)
      error_message = "The main user cannot change to ${try(var.master_user.name, "null")}. Take the old name back, and make another user with SQL."
    }
  }

  depends_on = [data.aws_kms_key.this, module.log_group, terraform_data.fixed]
}

resource "aws_redshiftserverless_workgroup" "this" {
  count = local.is_cluster ? 0 : 1

  workgroup_name       = local.warehouse_name
  namespace_name       = aws_redshiftserverless_namespace.this[0].namespace_name
  base_capacity        = local.serverless.price_performance == null ? local.serverless.base_capacity : null
  max_capacity         = local.serverless.max_capacity
  subnet_ids           = var.subnet_ids
  security_group_ids   = var.security_group_ids
  port                 = var.port
  enhanced_vpc_routing = var.vpc_routing
  publicly_accessible  = var.public_access
  track_name           = var.track
  tags                 = local.tags

  price_performance_target {
    enabled = local.serverless.price_performance != null
    level   = local.serverless.price_performance
  }

  dynamic "config_parameter" {
    for_each = local.serverless_parameters

    content {
      parameter_key   = config_parameter.key
      parameter_value = config_parameter.value
    }
  }

  lifecycle {
    ignore_changes = [namespace_name, workgroup_name]

    precondition {
      condition     = length(local.zones) >= local.zones_needed
      error_message = "subnet_ids must be in at least ${local.zones_needed} zones. Got ${join(", ", local.zones)}. Two are enough with vpc_routing = false."
    }
  }
}

resource "aws_redshiftserverless_usage_limit" "this" {
  for_each = local.is_cluster ? {} : var.usage_limits

  resource_arn  = aws_redshiftserverless_workgroup.this[0].arn
  usage_type    = local.usage_types[each.value.type].api
  amount        = each.value.amount
  period        = each.value.period
  breach_action = local.usage_actions[each.value.action]
}

resource "aws_redshiftserverless_snapshot" "this" {
  for_each = local.is_cluster ? {} : var.snapshots

  namespace_name   = aws_redshiftserverless_namespace.this[0].namespace_name
  snapshot_name    = "${local.warehouse_name}-${each.key}"
  retention_period = each.value

  depends_on = [aws_redshiftserverless_workgroup.this]
}

