resource "aws_db_proxy" "this" {
  name                   = local.rendered_name
  engine_family          = "POSTGRESQL"
  role_arn               = module.role.arn
  vpc_subnet_ids         = local.subnet_ids
  vpc_security_group_ids = var.network.security_group_ids
  require_tls            = true
  default_auth_scheme    = "NONE"
  idle_client_timeout    = var.connection.idle_client_timeout

  dynamic "auth" {
    for_each = var.secret_arns

    content {
      auth_scheme               = "SECRETS"
      secret_arn                = auth.value
      iam_auth                  = var.auth.iam_auth
      client_password_auth_type = var.auth.client_password_auth_type
      description               = auth.key
    }
  }

  tags = local.tags

  # The role's inline policy must exist before CreateDBProxy validates the role.
  depends_on = [module.role]

  lifecycle {
    precondition {
      condition     = length(local.subnet_vpc_ids) == 1
      error_message = "network.subnets must all be in one VPC. Got VPCs: ${join(", ", local.subnet_vpc_ids)}."
    }

    precondition {
      condition     = length(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone_id])) >= 2
      error_message = "network.subnets must span at least two Availability Zones. Got AZ IDs: ${join(", ", [for label, subnet in data.aws_subnet.this : "${label}=${subnet.availability_zone_id}"])}."
    }

    precondition {
      condition     = alltrue([for subnet in data.aws_subnet.this : !contains(local.unsupported_az_ids, subnet.availability_zone_id)])
      error_message = "network.subnets has subnets in Availability Zones where RDS Proxy is not available (${join(", ", local.unsupported_az_ids)}): ${join(", ", [for label, subnet in data.aws_subnet.this : "${label}=${subnet.availability_zone_id}" if contains(local.unsupported_az_ids, subnet.availability_zone_id)])}."
    }

    precondition {
      condition     = data.aws_vpc.this.instance_tenancy == "default"
      error_message = "The VPC ${local.vpc_id} has instance tenancy ${data.aws_vpc.this.instance_tenancy}. RDS Proxy needs a VPC with default tenancy."
    }

    precondition {
      condition     = alltrue([for group in data.aws_security_group.this : group.vpc_id == local.vpc_id && group.name != "default"])
      error_message = "network.security_group_ids must be groups in the subnets' VPC ${local.vpc_id} and not the VPC default group. Invalid: ${join(", ", [for group in data.aws_security_group.this : "${group.id} (vpc ${group.vpc_id}, name ${group.name})" if group.vpc_id != local.vpc_id || group.name == "default"])}."
    }

    precondition {
      condition     = data.aws_db_subnet_group.target.vpc_id == local.vpc_id
      error_message = "The target database is in VPC ${data.aws_db_subnet_group.target.vpc_id} (DB subnet group ${data.aws_db_subnet_group.target.name}); the proxy subnets are in VPC ${local.vpc_id}. RDS Proxy must be in the database's VPC."
    }

    precondition {
      condition     = length(local.role_policy_json) <= 10240
      error_message = "The proxy role policy is ${length(local.role_policy_json)} characters; IAM allows 10,240 per role (inline policies, whitespace not counted). Use fewer secret_arns or split the secrets across proxies."
    }
  }
}
