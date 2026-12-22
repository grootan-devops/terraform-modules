resource "aws_dsql_cluster" "this" {
  deletion_protection_enabled = var.cluster.deletion_protection_enabled
  force_destroy               = var.cluster.force_destroy

  # Always the caller's customer managed key, read back by the inline key check; never
  # "AWS_OWNED_KMS_KEY".
  kms_encryption_key = data.aws_kms_key.this.arn

  dynamic "multi_region_properties" {
    for_each = var.multi_region == null ? [] : [var.multi_region]

    content {
      witness_region = multi_region_properties.value.witness_region
    }
  }

  tags = local.tags

  lifecycle {
    # AWS rejects a witness in the cluster's own Region at apply; catch it at plan, also when the
    # cluster is created without peers.
    precondition {
      condition     = var.multi_region == null ? true : var.multi_region.witness_region != data.aws_region.current.region
      error_message = "multi_region.witness_region is \"${try(var.multi_region.witness_region, "null")}\", the Region this cluster is created in. Allowed: a witness Region other than ${data.aws_region.current.region}."
    }
  }
}
