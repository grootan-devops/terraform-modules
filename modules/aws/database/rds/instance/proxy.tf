module "proxy" {
  source = "../proxy"
  count  = var.proxy == null ? 0 : 1

  application                 = var.application
  environment                 = var.environment
  name                        = var.name
  proxy_name                  = coalesce(var.proxy.name, local.instance_name)
  tags                        = var.tags
  engine                      = var.engine
  iam_users                   = local.proxy_iam_users
  secrets                     = var.proxy.secrets
  role                        = var.proxy.role
  managed_policy_arns         = var.proxy.managed_policy_arns
  permissions_boundary_arn    = var.proxy.permissions_boundary_arn
  subnet_ids                  = var.proxy.subnet_ids == null ? var.subnet_ids : var.proxy.subnet_ids
  security_group_ids          = var.proxy.security_group_ids == null ? var.security_group_ids : var.proxy.security_group_ids
  pool                        = var.proxy.pool
  idle_client_timeout_seconds = var.proxy.idle_client_timeout_seconds
  encryption                  = var.encryption
  kms_key_arn                 = var.kms_key_arn
  logs                        = var.proxy.logs
  alarms                      = var.proxy.alarms
  alerts                      = var.proxy.alerts

  target = {
    type        = "instance"
    id          = concat([aws_db_instance.this.identifier], [for replica in values(aws_db_instance.replica) : replica.identifier])[0]
    resource_id = var.proxy.role == null && length(local.proxy_iam_users) > 0 ? aws_db_instance.this.resource_id : null
  }
}
