resource "aws_vpc_encryption_control" "this" {
  count = var.encryption_control == null ? 0 : 1

  vpc_id                                 = aws_vpc.this.id
  mode                                   = var.encryption_control.mode
  internet_gateway_exclusion             = contains(var.encryption_control.exclusions, "internet_gateway") ? "enable" : null
  nat_gateway_exclusion                  = contains(var.encryption_control.exclusions, "nat_gateway") ? "enable" : null
  egress_only_internet_gateway_exclusion = contains(var.encryption_control.exclusions, "egress_only_internet_gateway") ? "enable" : null
  virtual_private_gateway_exclusion      = contains(var.encryption_control.exclusions, "virtual_private_gateway") ? "enable" : null
  vpc_peering_exclusion                  = contains(var.encryption_control.exclusions, "vpc_peering") ? "enable" : null
  lambda_exclusion                       = contains(var.encryption_control.exclusions, "lambda") ? "enable" : null
  vpc_lattice_exclusion                  = contains(var.encryption_control.exclusions, "vpc_lattice") ? "enable" : null
  elastic_file_system_exclusion          = contains(var.encryption_control.exclusions, "elastic_file_system") ? "enable" : null
  tags                                   = local.tags
}
