data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_availability_zones" "this" {}

data "aws_eip" "nat" {
  for_each = local.nat_caller_addresses

  id = each.value
}

data "aws_vpc_endpoint_service" "gateway" {
  for_each = local.gateway_endpoints

  service      = each.key
  service_type = "Gateway"
}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}
