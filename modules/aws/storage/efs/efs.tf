resource "aws_efs_file_system" "this" {
  # creation_token stays unset (the provider generates one): it is ForceNew, so a name-derived
  # token would replace the file system on a rename.
  encrypted        = true
  kms_key_id       = data.aws_kms_key.this.arn
  performance_mode = "generalPurpose"

  throughput_mode                 = var.throughput.mode
  provisioned_throughput_in_mibps = var.throughput.mode == "provisioned" ? var.throughput.provisioned_mibps : null

  availability_zone_name = var.ha.multi_az ? null : var.ha.availability_zone_name

  dynamic "lifecycle_policy" {
    for_each = local.lifecycle_policies

    content {
      transition_to_ia                    = lifecycle_policy.value.field == "transition_to_ia" ? lifecycle_policy.value.value : null
      transition_to_archive               = lifecycle_policy.value.field == "transition_to_archive" ? lifecycle_policy.value.value : null
      transition_to_primary_storage_class = lifecycle_policy.value.field == "transition_to_primary_storage_class" ? lifecycle_policy.value.value : null
    }
  }

  # No other file system can overwrite this one as a replication destination.
  protection {
    replication_overwrite = "ENABLED"
  }

  tags = local.tags
}
