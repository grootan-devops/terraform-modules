data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_subnet" "this" {
  count = local.own_connector ? length(var.network.subnet_ids) : 0

  id = var.network.subnet_ids[count.index]
}
