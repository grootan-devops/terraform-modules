resource "aws_s3_access_point" "this" {
  for_each = var.access_points

  bucket = aws_s3_directory_bucket.this.bucket
  name   = "${local.base_name}-${each.key}--${var.zone_id}--xa-s3"
  tags   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "vpc_configuration" {
    for_each = each.value.vpc == null ? [] : [each.value.vpc]

    content {
      vpc_id = vpc_configuration.value.id
    }
  }
}

resource "aws_s3control_directory_bucket_access_point_scope" "this" {
  for_each = { for label, point in var.access_points : label => point if length(point.prefixes) + length(point.permissions) > 0 }

  account_id = local.account_id
  name       = aws_s3_access_point.this[each.key].name

  scope {
    prefixes    = each.value.prefixes
    permissions = each.value.permissions
  }
}

resource "aws_s3control_access_point_policy" "this" {
  for_each = { for label, point in var.access_points : label => point if length(point.allow) > 0 }

  access_point_arn = aws_s3_access_point.this[each.key].arn

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.allow_statements["point/${each.key}"]
  })

  depends_on = [aws_s3control_directory_bucket_access_point_scope.this]
}
