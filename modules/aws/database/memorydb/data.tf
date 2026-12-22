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
    # MemoryDB uses the key in the cluster's own Region.
    postcondition {
      condition     = split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the cluster is created."
    }
  }
}

# Keyed by list index so the keys are known at plan even when the subnet IDs are not.
data "aws_subnet" "this" {
  for_each = { for index, id in var.network.subnet_ids : tostring(index) => id }

  id = each.value
}

# Read only when access.acl_name attaches an existing ACL.
data "aws_memorydb_acl" "existing" {
  count = var.access.acl_name == null ? 0 : 1

  name = var.access.acl_name

  lifecycle {
    postcondition {
      condition     = self.name != "open-access" && !contains(try(tolist(self.user_names), []), "default")
      error_message = "access.acl_name ${self.name} is the open-access ACL or holds the default user, which can run every command without a password. Attach an ACL with restricted users."
    }
  }
}

# Read only when backup.restore_snapshot_name restores the cluster from a snapshot.
data "aws_memorydb_snapshot" "restore" {
  count = var.backup.restore_snapshot_name == null ? 0 : 1

  name = var.backup.restore_snapshot_name

  lifecycle {
    postcondition {
      condition     = length(try(self.cluster_configuration, [])) == 1
      error_message = "backup.restore_snapshot_name ${self.name} has no cluster configuration: the snapshot does not exist or is not readable."
    }
    # A tiered (r6gd) snapshot restores only into a tiered cluster, and the reverse.
    postcondition {
      condition     = startswith(try(self.cluster_configuration[0].node_type, ""), "db.r6gd.") == local.data_tiering
      error_message = "backup.restore_snapshot_name ${self.name} was taken from node type ${try(self.cluster_configuration[0].node_type, "unknown")} and cluster.node_type is ${var.cluster.node_type}. A data-tiering (db.r6gd) snapshot restores only into a db.r6gd cluster, and a non-tiered snapshot only into a non-tiered cluster."
    }
  }
}
