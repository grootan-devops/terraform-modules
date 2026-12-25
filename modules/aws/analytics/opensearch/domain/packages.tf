resource "aws_opensearch_package" "this" {
  for_each = var.packages

  package_name        = "${local.domain_name}-${each.key}"
  package_type        = each.value.type == "plugin" ? "ZIP-PLUGIN" : "TXT-DICTIONARY"
  package_description = "The ${each.value.type} ${each.key} of ${local.domain_name}."
  engine_version      = each.value.type == "plugin" ? "OpenSearch_${var.engine_version}" : null

  package_source {
    s3_bucket_name = each.value.bucket
    s3_key         = each.value.key
  }
}

resource "aws_opensearch_package_association" "this" {
  for_each = var.packages

  domain_name = aws_opensearch_domain.this.domain_name
  package_id  = aws_opensearch_package.this[each.key].id
}
