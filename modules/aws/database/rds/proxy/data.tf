data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_subnet" "this" {
  for_each = var.network.subnets

  id = each.value
}

data "aws_vpc" "this" {
  id = local.vpc_id
}

data "aws_security_group" "this" {
  for_each = { for index, id in var.network.security_group_ids : tostring(index) => id }

  id = each.value
}

# Metadata only (kms_key_id). The secret value is never read.
data "aws_secretsmanager_secret" "this" {
  for_each = var.secret_arns

  arn = each.value

  lifecycle {
    precondition {
      condition     = split(":", each.value)[4] == data.aws_caller_identity.current.account_id
      error_message = "secret_arns[\"${each.key}\"] is in account ${split(":", each.value)[4]}, not the caller's account ${data.aws_caller_identity.current.account_id}. Cross-account secrets are not supported by this module."
    }

    precondition {
      condition     = split(":", each.value)[1] == data.aws_partition.current.partition
      error_message = "secret_arns[\"${each.key}\"] is in partition ${split(":", each.value)[1]}, not the caller's partition ${data.aws_partition.current.partition}."
    }

    precondition {
      condition     = split(":", each.value)[3] == data.aws_region.current.region
      error_message = "secret_arns[\"${each.key}\"] is in Region ${split(":", each.value)[3]}, not the proxy's Region ${data.aws_region.current.region}. Cross-Region secrets are not supported by this module."
    }

    postcondition {
      condition     = self.kms_key_id != null && self.kms_key_id != ""
      error_message = "secret_arns[\"${each.key}\"] is encrypted with the AWS managed key aws/secretsmanager. Encrypt the secret with a customer managed symmetric KMS key (security/kms)."
    }
  }
}

# The key that encrypts each secret (key ID, key ARN or alias ARN as Secrets Manager returns it).
# Secrets Manager supports only symmetric encryption keys.
data "aws_kms_key" "secret" {
  for_each = var.secret_arns

  key_id = data.aws_secretsmanager_secret.this[each.key].kms_key_id

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "The key ${self.arn} of secret_arns[\"${each.key}\"] must be an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "The key ${self.arn} of secret_arns[\"${each.key}\"] must be a customer managed key."
    }
    postcondition {
      condition     = contains(["SYMMETRIC_DEFAULT"], self.key_spec)
      error_message = "The key ${self.arn} of secret_arns[\"${each.key}\"] must have key spec SYMMETRIC_DEFAULT. Got ${self.key_spec}."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "The key ${self.arn} of secret_arns[\"${each.key}\"] must have key usage ENCRYPT_DECRYPT. Got ${self.key_usage}."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "The key ${self.arn} of secret_arns[\"${each.key}\"] must be in the caller's account ${data.aws_caller_identity.current.account_id}. Got ${self.aws_account_id}."
    }
  }
}

# target.type (known at plan) picks the data source; target.arn may be unknown until apply, and
# the read then waits for the database. The ARN's type is checked before the read, at plan when the
# ARN is known and at apply otherwise: a read by the wrong identifier would fail with "not found".
data "aws_db_instance" "target" {
  count = var.target.type == "instance" ? 1 : 0

  db_instance_identifier = local.target_identifier

  lifecycle {
    precondition {
      condition     = local.target_parts[5] == local.target_arn_type
      error_message = "target.arn ${var.target.arn} is a ${local.target_parts[5]} ARN but target.type is ${var.target.type}. Allowed: type instance with an arn:...:db:<id> ARN, type cluster with an arn:...:cluster:<id> ARN."
    }

    precondition {
      condition     = local.target_parts[1] == data.aws_partition.current.partition && local.target_parts[3] == data.aws_region.current.region && local.target_parts[4] == data.aws_caller_identity.current.account_id
      error_message = "target.arn ${var.target.arn} must be in the caller's partition ${data.aws_partition.current.partition}, Region ${data.aws_region.current.region} and account ${data.aws_caller_identity.current.account_id}."
    }

    postcondition {
      condition     = self.engine == "postgres" && (self.replicate_source_db == null || self.replicate_source_db == "") && (self.db_cluster_identifier == null || self.db_cluster_identifier == "")
      error_message = "target.arn ${var.target.arn} must name a standalone RDS for PostgreSQL writer instance (engine postgres, not a read replica, not a cluster member). Got engine ${self.engine}, replicate_source_db \"${coalesce(self.replicate_source_db, "none")}\", db_cluster_identifier \"${coalesce(self.db_cluster_identifier, "none")}\". For an Aurora or Multi-AZ DB cluster, pass the cluster ARN (arn:...:cluster:<id>)."
    }
  }
}

data "aws_rds_cluster" "target" {
  count = var.target.type == "cluster" ? 1 : 0

  cluster_identifier = local.target_identifier

  lifecycle {
    precondition {
      condition     = local.target_parts[5] == local.target_arn_type
      error_message = "target.arn ${var.target.arn} is a ${local.target_parts[5]} ARN but target.type is ${var.target.type}. Allowed: type instance with an arn:...:db:<id> ARN, type cluster with an arn:...:cluster:<id> ARN."
    }

    precondition {
      condition     = local.target_parts[1] == data.aws_partition.current.partition && local.target_parts[3] == data.aws_region.current.region && local.target_parts[4] == data.aws_caller_identity.current.account_id
      error_message = "target.arn ${var.target.arn} must be in the caller's partition ${data.aws_partition.current.partition}, Region ${data.aws_region.current.region} and account ${data.aws_caller_identity.current.account_id}."
    }

    postcondition {
      condition     = contains(["aurora-postgresql", "postgres"], self.engine) && self.engine_mode != "serverless"
      error_message = "target.arn ${var.target.arn} must name an Aurora PostgreSQL or Multi-AZ RDS for PostgreSQL cluster that is not Aurora Serverless v1. Got engine ${self.engine}, engine_mode ${self.engine_mode}."
    }
  }
}

data "aws_db_subnet_group" "target" {
  name = var.target.type == "instance" ? one(data.aws_db_instance.target[*].db_subnet_group) : one(data.aws_rds_cluster.target[*].db_subnet_group_name)
}
