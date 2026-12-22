# The standalone resource, never the inline allowed_principals argument: the provider overwrites
# one with the other, and the inline argument is Optional+Computed, so removals would not apply.
resource "aws_vpc_endpoint_service_allowed_principal" "this" {
  for_each = var.endpoint_service.create ? var.endpoint_service.allowed_principals : {}

  vpc_endpoint_service_id = aws_vpc_endpoint_service.this[0].id
  principal_arn           = each.value
}
