data "aws_partition" "current" {}

data "aws_region" "current" {}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}
