data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_cloudcontrolapi_resource" "identity" {
  count = local.is_domain ? 1 : 0

  type_name  = "AWS::SES::EmailIdentity"
  identifier = aws_sesv2_email_identity.this.id
}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}
