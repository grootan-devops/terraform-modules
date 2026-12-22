# The provider sets this resource's id to "<resource_arn>,<license_configuration_arn>" (provider
# source and import format; the provider docs page says the configuration ARN). The module keys
# associations by the association key and does not export the id.
resource "aws_licensemanager_association" "this" {
  for_each = var.associations

  license_configuration_arn = aws_licensemanager_license_configuration.this[each.value.license_configuration_key].arn
  resource_arn              = each.value.resource_arn
}
