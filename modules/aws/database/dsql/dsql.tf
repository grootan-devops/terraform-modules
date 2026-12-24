resource "terraform_data" "created" {
  input = { witness_region = var.witness_region }

  lifecycle {
    ignore_changes = [input]
  }
}

resource "aws_dsql_cluster" "this" {
  deletion_protection_enabled = true
  force_destroy               = !var.deletion_protection
  kms_encryption_key          = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : "AWS_OWNED_KMS_KEY"
  tags                        = local.tags

  dynamic "multi_region_properties" {
    for_each = var.witness_region == null ? [] : [var.witness_region]

    content {
      witness_region = multi_region_properties.value
    }
  }

  lifecycle {
    precondition {
      condition     = var.witness_region == null || coalesce(var.witness_region, "none") != data.aws_region.current.region
      error_message = "witness_region must be another Region than that of the cluster. Got \"${coalesce(var.witness_region, "null")}\" twice."
    }

    precondition {
      condition     = terraform_data.created.output.witness_region == var.witness_region
      error_message = "witness_region cannot change: AWS would need a new, empty cluster. It was \"${coalesce(terraform_data.created.output.witness_region, "null")}\" at the start. Put it back, and make a new cluster with another module call."
    }
  }
}

resource "aws_dsql_cluster_peering" "this" {
  count = var.peer == null ? 0 : 1

  identifier     = aws_dsql_cluster.this.identifier
  clusters       = [var.peer.arn]
  witness_region = var.witness_region

  lifecycle {
    precondition {
      condition     = split(":", var.peer.arn)[3] != data.aws_region.current.region
      error_message = "peer.arn must be a cluster in another Region than ${data.aws_region.current.region}, the Region of this cluster. Got \"${var.peer.arn}\"."
    }
  }
}
