resource "aws_s3control_access_grants_instance" "this" {
  count = var.access_grants.create ? 1 : 0

  identity_center_arn = var.access_grants.identity_center_arn
  tags                = local.tags
}

resource "aws_s3control_access_grants_instance_resource_policy" "this" {
  count = var.access_grants.create && length(var.access_grants.account_ids) > 0 ? 1 : 0

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "UseGrantsFromOtherAccounts"
      Effect    = "Allow"
      Principal = { AWS = [for id in sort(var.access_grants.account_ids) : "arn:${data.aws_partition.current.partition}:iam::${id}:root"] }
      Action    = local.access_grants_actions
      Resource  = aws_s3control_access_grants_instance.this[0].access_grants_instance_arn
    }]
  })
}
