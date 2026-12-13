locals {
  rendered_name    = "${var.application}-${var.environment}-${var.name}"
  account_root_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"
}
