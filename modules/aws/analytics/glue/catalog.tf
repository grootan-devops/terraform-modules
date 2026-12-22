resource "aws_glue_catalog_database" "this" {
  for_each = var.catalog_databases

  name         = each.key
  description  = each.value.description
  location_uri = each.value.location_uri
  parameters   = each.value.parameters
}

# Account-wide singleton per Region. Only one stack per account and Region may own it.
resource "aws_glue_data_catalog_encryption_settings" "this" {
  data_catalog_encryption_settings {
    connection_password_encryption {
      aws_kms_key_id                       = data.aws_kms_key.this.arn
      return_connection_password_encrypted = false
    }

    encryption_at_rest {
      catalog_encryption_mode = "SSE-KMS"
      sse_aws_kms_key_id      = data.aws_kms_key.this.arn
    }
  }
}
