resource "aws_securitylake_aws_log_source" "this" {
  for_each = var.log_sources

  region = data.aws_region.current.region

  source {
    source_name    = each.key
    source_version = each.value.source_version
    regions        = each.value.regions
    accounts       = each.value.accounts
  }

  depends_on = [aws_securitylake_data_lake.this]
}
