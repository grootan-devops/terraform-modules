resource "aws_dsql_stream" "this" {
  for_each = var.streams

  cluster_identifier = aws_dsql_cluster.this.identifier
  format             = "JSON"
  ordering           = "UNORDERED"
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  target_definition {
    kinesis {
      stream_arn = each.value.kinesis_stream_arn
      role_arn   = local.role_arn
    }
  }

  lifecycle {
    precondition {
      condition     = split(":", each.value.kinesis_stream_arn)[3] == data.aws_region.current.region && split(":", each.value.kinesis_stream_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "streams[\"${each.key}\"].kinesis_stream_arn must be a stream in ${data.aws_region.current.region} and the account ${data.aws_caller_identity.current.account_id}, where the cluster is. Got \"${each.value.kinesis_stream_arn}\"."
    }
  }

  depends_on = [module.role, aws_dsql_cluster_peering.this]
}
