resource "aws_verifiedaccess_instance" "this" {
  description  = local.instance_description
  fips_enabled = var.fips_enabled
  tags         = local.tags
}
