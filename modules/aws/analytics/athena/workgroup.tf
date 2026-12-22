resource "aws_athena_workgroup" "this" {
  name          = local.rendered_name
  description   = var.description
  state         = var.state
  force_destroy = var.force_destroy

  configuration {
    enforce_workgroup_configuration    = var.enforce_workgroup_configuration
    publish_cloudwatch_metrics_enabled = var.publish_cloudwatch_metrics
    bytes_scanned_cutoff_per_query     = var.bytes_scanned_cutoff_per_query
    requester_pays_enabled             = var.requester_pays_enabled

    engine_version {
      selected_engine_version = var.engine_version
    }

    result_configuration {
      output_location       = var.output_location
      expected_bucket_owner = var.expected_bucket_owner

      encryption_configuration {
        encryption_option = "SSE_KMS"
        kms_key_arn       = data.aws_kms_key.this.arn
      }
    }

    customer_content_encryption_configuration {
      kms_key = data.aws_kms_key.this.arn
    }
  }

  tags = local.tags
}
