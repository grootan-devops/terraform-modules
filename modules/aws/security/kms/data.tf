data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "primary" {
  count = var.replica.create ? 1 : 0
}

data "aws_region" "replica" {
  count    = var.replica.create ? 1 : 0
  provider = aws.replica
}
