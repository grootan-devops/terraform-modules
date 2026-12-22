resource "aws_iam_role" "this" {
  name                  = local.role_name
  path                  = var.path
  description           = var.description
  assume_role_policy    = local.assume_role_policy
  max_session_duration  = var.max_session_duration
  permissions_boundary  = var.permissions_boundary_arn
  force_detach_policies = var.force_detach_policies
  tags                  = local.tags

  lifecycle {
    precondition {
      condition     = var.permissions_boundary_arn == null ? true : split(":", var.permissions_boundary_arn)[1] == data.aws_partition.current.partition
      error_message = "permissions_boundary_arn ${coalesce(var.permissions_boundary_arn, "null")} must be in the current partition ${data.aws_partition.current.partition}."
    }

    precondition {
      condition     = alltrue([for service in var.trusted_services : !endswith(service, ".amazonaws.com.cn") || data.aws_partition.current.partition == "aws-cn"])
      error_message = "trusted_services ending in .amazonaws.com.cn are valid only in the aws-cn partition; the current partition is ${data.aws_partition.current.partition}. Got: ${join(", ", [for service in var.trusted_services : service if endswith(service, ".amazonaws.com.cn")])}."
    }

    precondition {
      condition     = length(local.foreign_trust_arns) == 0
      error_message = "Every ARN in trust_conditions, trusted_principals, trusted_oidc and trusted_saml must be in the current partition ${data.aws_partition.current.partition}. Rejected: ${join(", ", local.foreign_trust_arns)}."
    }

    precondition {
      condition     = alltrue([for audiences in values(local.saml_audiences) : length(audiences) > 0])
      error_message = "trusted_saml[*].audiences has no default in the partition ${data.aws_partition.current.partition}. Set it for: ${join(", ", [for key, audiences in local.saml_audiences : key if length(audiences) == 0])}."
    }
  }
}
