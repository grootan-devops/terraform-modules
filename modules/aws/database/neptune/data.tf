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
    postcondition {
      condition     = try(split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region, false)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the cluster is created."
    }
  }
}

# An engine version that does not exist in the Region fails the lookup at plan.
data "aws_neptune_engine_version" "this" {
  version = var.database.engine_version

  lifecycle {
    postcondition {
      condition     = length(var.logging.exports) == 0 || self.supports_log_exports_to_cloudwatch
      error_message = "logging.exports is ${jsonencode(var.logging.exports)} but Neptune ${self.version_actual} does not support log exports to CloudWatch Logs in this Region. Set logging.exports = [] or choose another engine version."
    }
    postcondition {
      condition     = length(setsubtract(var.logging.exports, coalesce(self.exportable_log_types, []))) == 0
      error_message = "Log types ${jsonencode(setsubtract(var.logging.exports, coalesce(self.exportable_log_types, [])))} cannot be exported by Neptune ${self.version_actual}. Exportable: ${jsonencode(coalesce(self.exportable_log_types, []))}. Set logging.exports."
    }
  }
}

# Provisioned classes only: Neptune Serverless has no orderable-instance entry to check.
data "aws_neptune_orderable_db_instance" "this" {
  count = local.is_serverless ? 0 : 1

  engine_version = var.database.engine_version
  instance_class = var.capacity.instance_class
  vpc            = true

  lifecycle {
    postcondition {
      condition     = !var.access.iam_database_authentication || self.supports_iam_database_authentication
      error_message = "capacity.instance_class ${var.capacity.instance_class} on Neptune ${var.database.engine_version} does not support IAM database authentication. Choose another class or set access.iam_database_authentication = false."
    }
    postcondition {
      condition     = self.supports_storage_encryption
      error_message = "capacity.instance_class ${var.capacity.instance_class} on Neptune ${var.database.engine_version} does not support storage encryption, which this module requires. Choose another class."
    }
  }
}

data "aws_subnet" "this" {
  for_each = var.network.subnets

  id = each.value
}

# Keyed by list position so security group IDs unknown at plan still plan.
data "aws_security_group" "this" {
  for_each = { for index, id in var.network.security_group_ids : tostring(index) => id }

  id = each.value

  lifecycle {
    postcondition {
      condition     = contains([for subnet in data.aws_subnet.this : subnet.vpc_id], self.vpc_id)
      error_message = "network.security_group_ids[${each.key}] ${each.value} is in VPC ${self.vpc_id}, not in the VPC of network.subnets (${join(", ", distinct([for subnet in data.aws_subnet.this : subnet.vpc_id]))})."
    }
  }
}
