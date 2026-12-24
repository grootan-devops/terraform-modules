module "proxy" {
  source = "../proxy"
  count  = var.proxy == null ? 0 : 1

  application                 = var.application
  environment                 = var.environment
  name                        = var.name
  proxy_name                  = coalesce(var.proxy.name, local.cluster_name)
  tags                        = var.tags
  engine                      = var.engine
  iam_users                   = local.proxy_iam_users
  secrets                     = var.proxy.secrets
  role                        = var.proxy.role
  managed_policy_arns         = var.proxy.managed_policy_arns
  permissions_boundary_arn    = var.proxy.permissions_boundary_arn
  subnet_ids                  = var.proxy.subnet_ids == null ? var.subnet_ids : var.proxy.subnet_ids
  security_group_ids          = var.proxy.security_group_ids == null ? var.security_group_ids : var.proxy.security_group_ids
  endpoints                   = var.proxy.endpoints
  pool                        = var.proxy.pool
  idle_client_timeout_seconds = var.proxy.idle_client_timeout_seconds
  encryption                  = var.encryption
  kms_key_arn                 = local.key_arn
  logs                        = var.proxy.logs
  alarms                      = var.proxy.alarms
  alerts                      = var.proxy.alerts

  target = {
    type        = "cluster"
    id          = one(distinct([for instance in aws_rds_cluster_instance.this : instance.cluster_identifier]))
    resource_id = var.proxy.role == null && length(local.proxy_iam_users) > 0 ? aws_rds_cluster.this.cluster_resource_id : null
  }
}

check "proxy_keeps_awake" {
  assert {
    condition     = var.proxy == null || var.limitless != null || !local.has_serverless || local.serverless.min_capacity > 0
    error_message = "The proxy keeps connections open, so the serverless instances of ${local.cluster_name} never pause. Set serverless.min_capacity to 0.5 or more: then the input says what happens, and this warning ends."
  }
}
