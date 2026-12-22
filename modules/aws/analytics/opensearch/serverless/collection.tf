resource "aws_opensearchserverless_collection" "this" {
  name                  = local.rendered_name
  type                  = var.collection.type
  description           = var.collection.description
  collection_group_name = local.collection_group.name
  standby_replicas      = "ENABLED"

  # Direct encryption with the caller's key; no encryption security policy is created. The key
  # cannot change after creation, so a new key replaces the collection.
  encryption_config = [{
    aws_owned_key = null
    kms_key_arn   = data.aws_kms_key.this.arn
  }]

  vector_options = var.collection.vector_acceleration == null ? null : [{
    serverless_vector_acceleration = var.collection.vector_acceleration
  }]

  tags = local.tags

  lifecycle {
    # L5: an AWS owned key must never slip in.
    postcondition {
      condition     = self.kms_key_arn == data.aws_kms_key.this.arn
      error_message = "Collection ${local.rendered_name} is encrypted with ${coalesce(self.kms_key_arn, "null")}, not the caller key ${data.aws_kms_key.this.arn}."
    }
  }
}
