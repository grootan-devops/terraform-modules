# Exclusions are sent only in enforce mode; AWS accepts them only there.
resource "aws_vpc_encryption_control" "this" {
  count = var.encryption_control.create ? 1 : 0

  vpc_id = aws_vpc.this.id
  mode   = var.encryption_control.mode

  internet_gateway_exclusion             = var.encryption_control.mode == "enforce" ? (var.encryption_control.internet_gateway_exclusion ? "enable" : "disable") : null
  egress_only_internet_gateway_exclusion = var.encryption_control.mode == "enforce" ? (var.encryption_control.egress_only_internet_gateway_exclusion ? "enable" : "disable") : null
  nat_gateway_exclusion                  = var.encryption_control.mode == "enforce" ? (var.encryption_control.nat_gateway_exclusion ? "enable" : "disable") : null
  virtual_private_gateway_exclusion      = var.encryption_control.mode == "enforce" ? (var.encryption_control.virtual_private_gateway_exclusion ? "enable" : "disable") : null
  vpc_peering_exclusion                  = var.encryption_control.mode == "enforce" ? (var.encryption_control.vpc_peering_exclusion ? "enable" : "disable") : null
  lambda_exclusion                       = var.encryption_control.mode == "enforce" ? (var.encryption_control.lambda_exclusion ? "enable" : "disable") : null
  elastic_file_system_exclusion          = var.encryption_control.mode == "enforce" ? (var.encryption_control.elastic_file_system_exclusion ? "enable" : "disable") : null
  vpc_lattice_exclusion                  = var.encryption_control.mode == "enforce" ? (var.encryption_control.vpc_lattice_exclusion ? "enable" : "disable") : null

  tags = merge(local.tags, { Name = "${local.rendered_name}-encryption-control" })
}
