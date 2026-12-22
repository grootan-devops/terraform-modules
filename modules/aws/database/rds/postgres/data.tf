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
    # KMS keys are Regional: RDS, Secrets Manager, Performance Insights and CloudWatch Logs use only a
    # key in the instance's Region. Cross-Region keys are not supported.
    postcondition {
      condition     = try(split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region, false)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the DB instance is created."
    }
  }
}

data "aws_rds_engine_version" "this" {
  engine  = "postgres"
  version = var.database.engine_version
  latest  = true

  lifecycle {
    postcondition {
      condition     = self.status == "available"
      error_message = "database.engine_version ${var.database.engine_version} resolves to postgres ${self.version_actual} with status ${self.status}. Allowed: a version whose status is available in this Region."
    }
    postcondition {
      condition     = length(setsubtract(var.logging.exports, self.exportable_log_types)) == 0
      error_message = "logging.exports ${jsonencode(var.logging.exports)} includes types postgres ${self.version_actual} cannot export: ${jsonencode(setsubtract(var.logging.exports, self.exportable_log_types))}. Allowed: ${jsonencode(self.exportable_log_types)}."
    }
  }
}

# Keyed by list index, not ID: the keys stay known at plan when the subnets and security groups are
# created in the same apply (for example by network/vpc), and the reads move to apply.
data "aws_subnet" "this" {
  for_each = { for index, id in var.network.subnet_ids : tostring(index) => id }

  id = each.value
}

data "aws_security_group" "this" {
  for_each = { for index, id in var.network.security_group_ids : tostring(index) => id }

  id = each.value

  lifecycle {
    postcondition {
      condition     = self.name != "default"
      error_message = "network.security_group_ids includes ${self.id}, the VPC's default security group. Allowed: dedicated security groups that admit only the database clients."
    }
    postcondition {
      condition     = contains([for subnet in data.aws_subnet.this : subnet.vpc_id], self.vpc_id)
      error_message = "Security group ${self.id} is in ${self.vpc_id}, but network.subnet_ids are in ${jsonencode(distinct([for subnet in data.aws_subnet.this : subnet.vpc_id]))}. Allowed: security groups in the subnets' VPC."
    }
  }
}
