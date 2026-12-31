resource "aws_redshift_resource_policy" "this" {
  count = length(local.all_sources) > 0 ? 1 : 0

  resource_arn = local.warehouse.namespace_arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "SendData"
        Effect    = "Allow"
        Principal = { Service = "redshift.amazonaws.com" }
        Action    = "redshift:AuthorizeInboundIntegration"
        Resource  = local.warehouse.namespace_arn
        Condition = { StringEquals = { "aws:SourceArn" = distinct(local.all_sources) } }
      },
      {
        Sid       = "StartZeroEtl"
        Effect    = "Allow"
        Principal = { AWS = distinct(concat(["arn:${local.partition}:iam::${local.account_id}:root"], var.allowed_sources.creator_arns)) }
        Action    = "redshift:CreateInboundIntegration"
        Resource  = local.warehouse.namespace_arn
      },
    ]
  })
}

resource "aws_redshift_integration" "this" {
  for_each = var.integrations

  integration_name = "${local.warehouse_name}-${each.key}"
  description      = "Zero-ETL from ${each.value.source_arn}"
  source_arn       = each.value.source_arn
  target_arn       = local.warehouse.namespace_arn
  kms_key_id       = var.kms_key_arn
  tags             = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_redshiftserverless_workgroup.this, aws_redshift_cluster.this, aws_redshift_resource_policy.this]
}

resource "aws_redshift_data_share_authorization" "this" {
  for_each = var.shares

  data_share_arn      = "arn:${local.partition}:redshift:${local.region}:${local.account_id}:datashare:${local.warehouse.namespace_id}/${each.value.share}"
  consumer_identifier = each.value.account_id
  allow_writes        = each.value.writes
}

resource "aws_redshift_data_share_consumer_association" "this" {
  for_each = var.received_shares

  data_share_arn = each.value.arn
  consumer_arn   = local.warehouse.namespace_arn
  allow_writes   = each.value.writes
}
