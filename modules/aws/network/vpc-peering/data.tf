data "aws_partition" "current" {}

data "aws_caller_identity" "requester" {}

data "aws_caller_identity" "accepter" {
  count = var.accepter.accept ? 1 : 0

  provider = aws.accepter
}

data "aws_region" "requester" {
  region = var.requester.region
}

data "aws_region" "accepter" {
  provider = aws.accepter

  region = var.accepter.region
}
