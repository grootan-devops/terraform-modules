locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # Catalog ARN: the Glue Data Catalog of this account and Region.
  catalog_arn = "arn:${data.aws_partition.current.partition}:glue:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:catalog"
}
