data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_caller_identity" "current" {}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}
