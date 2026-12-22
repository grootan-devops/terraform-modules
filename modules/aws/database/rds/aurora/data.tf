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
    # Aurora encrypts storage, backups, snapshots, Performance Insights and logs with a key in its own Region.
    postcondition {
      condition     = try(split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region, false)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the cluster is created."
    }
  }
}

# latest = true resolves a version prefix (16, 8.0) to the newest matching version; the lookup fails
# at plan when nothing matches.
data "aws_rds_engine_version" "this" {
  engine  = var.database.engine
  version = var.database.engine_version
  latest  = true

  lifecycle {
    # L4
    postcondition {
      condition     = self.version_actual != null && self.version_actual != "" && self.parameter_group_family != null && self.parameter_group_family != ""
      error_message = "database.engine_version ${var.database.engine_version} matches no ${var.database.engine} engine version with a parameter group family in this Region. Use a version listed by aws rds describe-db-engine-versions --engine ${var.database.engine}."
    }
    postcondition {
      condition     = length(setsubtract(local.log_exports, self.exportable_log_types)) == 0
      error_message = "Log types ${jsonencode(setsubtract(local.log_exports, self.exportable_log_types))} cannot be exported by ${var.database.engine} ${self.version_actual}. Exportable: ${jsonencode(self.exportable_log_types)}. Set logging.exports."
    }
    # V13
    postcondition {
      condition     = var.global.cluster == "none" || self.supports_global_databases
      error_message = "global.cluster is ${var.global.cluster} but ${var.database.engine} ${self.version_actual} does not support global databases in this Region. Choose a version that does."
    }
  }
}

data "aws_subnet" "this" {
  for_each = var.network.subnets

  id = each.value
}

# Keyed by list position so unknown security group IDs still plan.
data "aws_security_group" "this" {
  for_each = { for index, id in var.network.security_group_ids : tostring(index) => id }

  id = each.value

  lifecycle {
    # L3
    postcondition {
      condition     = self.name != "default"
      error_message = "network.security_group_ids[${each.key}] ${each.value} is the VPC default security group. Pass a caller-owned group that allows only the database port from the clients."
    }
    postcondition {
      condition     = contains([for subnet in data.aws_subnet.this : subnet.vpc_id], self.vpc_id)
      error_message = "network.security_group_ids[${each.key}] ${each.value} is in VPC ${self.vpc_id}, not in the VPC of network.subnets (${join(", ", distinct([for subnet in data.aws_subnet.this : subnet.vpc_id]))})."
    }
  }
}


data "aws_rds_global_cluster" "this" {
  count = var.global.cluster == "existing" ? 1 : 0

  identifier = var.global.identifier

  lifecycle {
    # G16
    postcondition {
      condition     = self.engine == var.database.engine && self.storage_encrypted
      error_message = "Global cluster ${var.global.identifier} has engine ${self.engine} and storage_encrypted = ${self.storage_encrypted}. Allowed: engine ${var.database.engine} (database.engine) with encrypted storage."
    }
    # G17: AWS recommends the same engine version in every Region; switchovers need it.
    postcondition {
      condition     = self.engine_version == data.aws_rds_engine_version.this.version_actual
      error_message = "Global cluster ${var.global.identifier} runs ${var.database.engine} ${self.engine_version}, but database.engine_version resolves to ${data.aws_rds_engine_version.this.version_actual}. Allowed: the same engine version in every Region; set database.engine_version to ${self.engine_version}."
    }
    # G18: one cluster per Region in a global database.
    postcondition {
      condition     = alltrue([for member in self.members : contains(values(local.member_arns), member.db_cluster_arn) || !contains(keys(local.member_arns), split(":", member.db_cluster_arn)[3])])
      error_message = "Global cluster ${var.global.identifier} already has members ${jsonencode([for member in self.members : member.db_cluster_arn if !contains(values(local.member_arns), member.db_cluster_arn) && contains(keys(local.member_arns), split(":", member.db_cluster_arn)[3])])} in Regions this module would add a cluster to. Allowed: Regions without another member (one cluster per Region)."
    }
  }
}

# L5: AWS adds a cluster to a global cluster that already has a writer as a secondary. A plan cannot
# block that, so this warns; the module supports joining as primary only.
check "global_primary" {
  assert {
    condition     = alltrue([for member in try(data.aws_rds_global_cluster.this[0].members, []) : !member.is_writer || member.db_cluster_arn == local.cluster_arn])
    error_message = "Global cluster ${coalesce(var.global.identifier, "null")} already has a writer member other than ${local.cluster_arn}. AWS would add this cluster as a secondary, which this module does not support. Use a global cluster without a primary."
  }
}

# Secondary Regions: every lookup runs through aws.secondary with the Region of the secondary.
data "aws_caller_identity" "secondary" {
  provider = aws.secondary
  count    = length(local.secondaries) > 0 ? 1 : 0

  lifecycle {
    # G19
    postcondition {
      condition     = self.account_id == data.aws_caller_identity.current.account_id
      error_message = "The aws.secondary provider works in account ${self.account_id}, not in ${data.aws_caller_identity.current.account_id}, the account of the primary cluster. Allowed: an aws.secondary configuration in the primary's account."
    }
  }
}

data "aws_kms_key" "secondary" {
  provider = aws.secondary
  for_each = local.secondaries

  region = each.key
  key_id = each.value.kms_key_arn

  lifecycle {
    # G20: the provider's Region is known only here.
    precondition {
      condition     = each.key != data.aws_region.current.region
      error_message = "global.secondaries lists ${each.key}, the primary cluster's Region. Allowed: Regions other than ${data.aws_region.current.region}."
    }
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "global.secondaries[${each.key}].kms_key_arn ${each.value.kms_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "global.secondaries[${each.key}].kms_key_arn ${each.value.kms_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = contains(["SYMMETRIC_DEFAULT"], self.key_spec)
      error_message = "global.secondaries[${each.key}].kms_key_arn ${each.value.kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "global.secondaries[${each.key}].kms_key_arn ${each.value.kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "global.secondaries[${each.key}].kms_key_arn ${each.value.kms_key_arn} must name a key in the caller's account."
    }
    postcondition {
      condition     = try(split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == each.key, false)
      error_message = "global.secondaries[${each.key}].kms_key_arn ${each.value.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${each.key}, where the secondary cluster is created."
    }
  }
}

# The secondary takes the primary's resolved version; this lookup proves the version exists and
# supports global databases in the secondary Region.
data "aws_rds_engine_version" "secondary" {
  provider = aws.secondary
  for_each = local.secondaries

  region  = each.key
  engine  = var.database.engine
  version = data.aws_rds_engine_version.this.version_actual

  lifecycle {
    # G21
    postcondition {
      condition     = self.version_actual == data.aws_rds_engine_version.this.version_actual && self.supports_global_databases
      error_message = "${var.database.engine} ${data.aws_rds_engine_version.this.version_actual} resolves to ${coalesce(self.version_actual, "nothing")} in ${each.key} with supports_global_databases = ${self.supports_global_databases}. Allowed: the primary's engine version, with global database support, in every secondary Region."
    }
  }
}

data "aws_subnet" "secondary" {
  provider = aws.secondary
  for_each = local.secondary_subnets

  region = each.value.region
  id     = each.value.id
}

data "aws_security_group" "secondary" {
  provider = aws.secondary
  for_each = local.secondary_security_groups

  region = each.value.region
  id     = each.value.id

  lifecycle {
    postcondition {
      condition     = self.name != "default"
      error_message = "global.secondaries[${each.value.region}].network.security_group_ids[${each.value.index}] ${each.value.id} is the VPC default security group. Pass a caller-owned group that allows only the database port from the clients."
    }
    postcondition {
      condition     = contains([for key, subnet in data.aws_subnet.secondary : subnet.vpc_id if local.secondary_subnets[key].region == each.value.region], self.vpc_id)
      error_message = "global.secondaries[${each.value.region}].network.security_group_ids[${each.value.index}] ${each.value.id} is in VPC ${self.vpc_id}, not in the VPC of that secondary's subnets."
    }
  }
}
