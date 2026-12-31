resource "aws_db_proxy" "this" {
  name                           = local.proxy_name
  engine_family                  = local.engine.family
  role_arn                       = local.role_arn
  default_auth_scheme            = length(var.iam_users) > 0 ? "IAM_AUTH" : "NONE"
  require_tls                    = true
  debug_logging                  = false
  idle_client_timeout            = var.idle_client_timeout_seconds
  vpc_subnet_ids                 = var.subnet_ids
  vpc_security_group_ids         = var.security_group_ids
  endpoint_network_type          = upper(var.network_type.endpoint)
  target_connection_network_type = upper(var.network_type.database)
  tags                           = local.tags

  dynamic "auth" {
    for_each = var.secrets

    content {
      auth_scheme               = "SECRETS"
      description               = "Database user ${auth.key}"
      secret_arn                = auth.value.arn
      iam_auth                  = auth.value.iam_login ? "REQUIRED" : "DISABLED"
      client_password_auth_type = auth.value.iam_login ? null : local.engine.password_type
    }
  }

  lifecycle {
    precondition {
      condition     = alltrue([for secret in values(var.secrets) : split(":", secret.arn)[1] == local.partition && split(":", secret.arn)[3] == local.region])
      error_message = "secrets[*].arn must be secrets in ${local.region}, where the proxy is. For a secret from another Region, use its replica here. Got ${jsonencode({ for user, secret in var.secrets : user => secret.arn })}."
    }
  }

  depends_on = [module.role, module.log_group]
}

resource "aws_db_proxy_default_target_group" "this" {
  db_proxy_name = aws_db_proxy.this.name

  connection_pool_config {
    max_connections_percent      = local.max_connections_percent
    max_idle_connections_percent = coalesce(var.pool.max_idle_connections_percent, floor(local.max_connections_percent / 2))
    connection_borrow_timeout    = var.pool.borrow_timeout_seconds
    init_query                   = var.pool.init_query
    session_pinning_filters      = var.pool.ignore_set_statements ? ["EXCLUDE_VARIABLE_SETS"] : null
  }

  lifecycle {
    replace_triggered_by = [aws_db_proxy.this.arn]
  }
}

check "pool" {
  assert {
    condition     = try(coalesce(aws_db_proxy_default_target_group.this.connection_pool_config[0].init_query, "-"), "-") == coalesce(var.pool.init_query, "-")
    error_message = "AWS still uses the old pool.init_query, because the provider cannot remove it. Set pool.init_query to \"SELECT 1\", or remove it with the AWS CLI, as the README says."
  }

  assert {
    condition     = length(coalesce(aws_db_proxy_default_target_group.this.connection_pool_config[0].session_pinning_filters, [])) == (var.pool.ignore_set_statements ? 1 : 0)
    error_message = "AWS still shares connections although a client used SET, because the provider cannot turn off pool.ignore_set_statements. Turn it off with the AWS CLI, as the README says."
  }
}

resource "aws_db_proxy_target" "this" {
  db_proxy_name          = aws_db_proxy.this.name
  target_group_name      = aws_db_proxy_default_target_group.this.name
  db_instance_identifier = var.target.type == "instance" ? var.target.id : null
  db_cluster_identifier  = var.target.type == "cluster" ? var.target.id : null

  lifecycle {
    replace_triggered_by = [aws_db_proxy.this.arn]
  }
}
