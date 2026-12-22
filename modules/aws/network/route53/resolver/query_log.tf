resource "aws_route53_resolver_query_log_config" "this" {
  count = local.create_query_log_config ? 1 : 0

  name            = "${local.rendered_name}-query-logs"
  destination_arn = local.create_log_group ? module.query_log_group[0].arn : var.logging.destination_arn

  tags = merge(local.tags, { Name = "${local.rendered_name}-query-logs" })

  lifecycle {
    # A log group or Firehose destination must be in this account and Region. S3 bucket ARNs carry
    # neither; a bucket in another account needs the owner's bucket policy (see the README).
    precondition {
      condition = local.create_log_group || try(startswith(var.logging.destination_arn, "arn:${data.aws_partition.current.partition}:s3:::") || (
        split(":", var.logging.destination_arn)[1] == data.aws_partition.current.partition &&
        split(":", var.logging.destination_arn)[3] == data.aws_region.current.region &&
        split(":", var.logging.destination_arn)[4] == data.aws_caller_identity.current.account_id
      ), false)
      error_message = "logging.destination_arn ${coalesce(var.logging.destination_arn, "null")} must be in partition ${data.aws_partition.current.partition}, Region ${data.aws_region.current.region} and account ${data.aws_caller_identity.current.account_id} (log group and Firehose destinations), or be an S3 bucket ARN in partition ${data.aws_partition.current.partition}."
    }
  }
}

resource "aws_route53_resolver_query_log_config_association" "this" {
  for_each = local.query_log_vpcs

  resolver_query_log_config_id = local.create_query_log_config ? aws_route53_resolver_query_log_config.this[0].id : data.aws_route53_resolver_query_log_config.existing[0].id
  resource_id                  = each.value
}
