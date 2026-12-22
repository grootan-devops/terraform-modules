resource "aws_athena_data_catalog" "this" {
  for_each = var.data_catalogs

  name        = each.key
  description = each.value.description
  type        = each.value.type

  parameters = each.value.type == "LAMBDA" ? {
    function = each.value.lambda_arn
    } : (
    each.value.catalog_id == null ? {} : { "catalog-id" = each.value.catalog_id }
  )

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
