resource "aws_vpc_encryption_control" "this" {
  count = var.encryption_control == null ? 0 : 1

  vpc_id                                 = aws_vpc.this.id
  mode                                   = var.encryption_control.mode
  internet_gateway_exclusion             = local.encryption_exclusions["internet_gateway"]
  nat_gateway_exclusion                  = local.encryption_exclusions["nat_gateway"]
  egress_only_internet_gateway_exclusion = local.encryption_exclusions["egress_only_internet_gateway"]
  virtual_private_gateway_exclusion      = local.encryption_exclusions["virtual_private_gateway"]
  vpc_peering_exclusion                  = local.encryption_exclusions["vpc_peering"]
  lambda_exclusion                       = local.encryption_exclusions["lambda"]
  vpc_lattice_exclusion                  = local.encryption_exclusions["vpc_lattice"]
  elastic_file_system_exclusion          = local.encryption_exclusions["elastic_file_system"]
  tags                                   = local.tags
}

locals {
  # disable, and not null: without a value the provider keeps an old exclusion. AWS takes them only with enforce.
  encryption_exclusions = {
    for part in ["internet_gateway", "nat_gateway", "egress_only_internet_gateway", "virtual_private_gateway", "vpc_peering", "lambda", "vpc_lattice", "elastic_file_system"] :
    part => try(var.encryption_control.mode, null) != "enforce" ? null : contains(var.encryption_control.exclusions, part) ? "enable" : "disable"
  }
}
