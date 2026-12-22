data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {
  count = length(var.replicas) > 0 ? 1 : 0
}
