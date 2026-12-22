data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "kms_key_arn ${var.kms_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = contains(["SYMMETRIC_DEFAULT"], self.key_spec)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in the caller's account."
    }
    # CloudWatch Logs needs the key in the log group's Region; the logs service principal is regional.
    postcondition {
      condition     = !local.create_log_group || try(split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region, false)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the query log group is created."
    }
  }
}

# Read only when an endpoint is created; a spoke that only associates shared rules needs no VPC read.
data "aws_vpc" "this" {
  count = length(local.endpoints) > 0 ? 1 : 0

  id = var.network.vpc_id

  lifecycle {
    postcondition {
      condition     = self.instance_tenancy != "dedicated"
      error_message = "VPC ${var.network.vpc_id} has dedicated instance tenancy. Route 53 Resolver endpoints are not supported in it; use a VPC with default tenancy."
    }
  }
}

data "aws_subnet" "this" {
  for_each = local.endpoint_subnets

  id = each.value.subnet_id

  lifecycle {
    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "Subnet ${self.id} (${each.key}) is in VPC ${self.vpc_id}, not network.vpc_id ${var.network.vpc_id}. Every endpoint subnet must be in the endpoint's VPC."
    }
    postcondition {
      condition     = (each.value.ip_type == "IPV6" || !self.ipv6_native) && (each.value.ip_type == "IPV4" || length(compact([self.ipv6_cidr_block])) > 0)
      error_message = "Subnet ${self.id} (${each.key}) does not fit the ${each.value.direction} endpoint's ip_type ${each.value.ip_type}: IPV4 and DUALSTACK need an IPv4 subnet (not IPv6-only), IPV6 and DUALSTACK need an IPv6 CIDR on the subnet. Subnet ipv6_native = ${self.ipv6_native}, ipv6_cidr_block = ${jsonencode(self.ipv6_cidr_block)}."
    }
    postcondition {
      condition = (each.value.ip == null ? true : try(cidrhost("${each.value.ip}/${split("/", self.cidr_block)[1]}", 0) == cidrhost(self.cidr_block, 0), false)) && (
        each.value.ipv6 == null ? true : try(cidrhost("${each.value.ipv6}/${split("/", self.ipv6_cidr_block)[1]}", 0) == cidrhost(self.ipv6_cidr_block, 0), false)
      )
      error_message = "Fixed address ${jsonencode({ ip = each.value.ip, ipv6 = each.value.ipv6 })} for ${each.key} is not inside subnet ${self.id} (${self.cidr_block}${length(compact([self.ipv6_cidr_block])) > 0 ? ", ${self.ipv6_cidr_block}" : ""}). Each fixed address must lie in the subnet at the same position."
    }
  }
}

data "aws_route53_resolver_rule" "shared" {
  for_each = var.shared_rules

  resolver_rule_id = each.value.rule_id

  lifecycle {
    postcondition {
      condition     = self.share_status == "SHARED_WITH_ME"
      error_message = "shared_rules.${each.key}: rule ${each.value.rule_id} has share_status ${self.share_status}. Allowed: SHARED_WITH_ME (a rule another account shared with this one through AWS RAM). Manage this account's own rules in rules."
    }
    # SHARED_WITH_ME already means another account owns the rule. The provider documents owner_id
    # ambiguously; the sandbox test confirms it is the owner (spec open question 5).
    postcondition {
      condition     = self.owner_id == each.value.owner_account_id
      error_message = "shared_rules.${each.key}: rule ${each.value.rule_id} reports owner \"${self.owner_id}\", but owner_account_id is ${each.value.owner_account_id}. Allowed: the declared owner account."
    }
    postcondition {
      condition     = contains(["FORWARD", "SYSTEM"], self.rule_type)
      error_message = "shared_rules.${each.key}: rule ${each.value.rule_id} has type ${self.rule_type}. Allowed: FORWARD or SYSTEM."
    }
  }
}

data "aws_route53_resolver_query_log_config" "existing" {
  count = var.logging.create && var.logging.existing_config_id != null ? 1 : 0

  resolver_query_log_config_id = var.logging.existing_config_id
}
