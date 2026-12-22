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
  }
}

# L4: the module manages NextGen collections only.
data "aws_opensearchserverless_collection_group" "existing" {
  for_each = var.collection_group.create ? {} : { this = var.collection_group.existing_name }

  name = each.value

  lifecycle {
    postcondition {
      condition     = self.generation == "NEXTGEN" && self.standby_replicas == "ENABLED"
      error_message = "collection_group.existing_name ${each.value} has generation ${coalesce(self.generation, "null")} and standby_replicas ${coalesce(self.standby_replicas, "null")}. Allowed: a NEXTGEN group with standby_replicas ENABLED."
    }
    # X9, existing group: an OCU alarm on a maximum of 0 has threshold 0 and is always in ALARM.
    # A group that reports no capacity limits gets the AWS default maximum of 96 (locals.tf).
    postcondition {
      condition = !var.alarms.create || (
        (contains(var.alarms.disabled, "search_ocu") || coalesce(try(self.capacity_limits[0].max_search_capacity_in_ocu, null), 96) > 0) &&
        (contains(var.alarms.disabled, "indexing_ocu") || coalesce(try(self.capacity_limits[0].max_indexing_capacity_in_ocu, null), 96) > 0)
      )
      error_message = "alarms.create = true and collection_group.existing_name ${each.value} has max_search_capacity_in_ocu = ${coalesce(try(self.capacity_limits[0].max_search_capacity_in_ocu, null), 96)} and max_indexing_capacity_in_ocu = ${coalesce(try(self.capacity_limits[0].max_indexing_capacity_in_ocu, null), 96)}: an OCU alarm on a maximum of 0 is always in ALARM. Allowed: a group maximum above 0, or the matching key (search_ocu, indexing_ocu) in alarms.disabled."
    }
  }
}
