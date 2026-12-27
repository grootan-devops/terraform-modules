resource "aws_glue_resource_policy" "this" {
  count = length(var.catalog_access) + length(var.zero_etl) > 0 ? 1 : 0

  policy        = local.catalog_policy
  enable_hybrid = "TRUE"

  lifecycle {
    precondition {
      condition     = length(local.catalog_policy) <= 10240
      error_message = "The policy of the catalog has ${length(local.catalog_policy)} characters, and Glue allows 10,240. Share with Lake Formation grants instead."
    }
  }
}
