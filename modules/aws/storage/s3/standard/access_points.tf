resource "aws_s3_access_point" "this" {
  for_each = var.access_points

  bucket = aws_s3_bucket.this.id
  name   = "${local.rendered_name}-${each.key}"
  tags   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  public_access_block_configuration {
    block_public_acls       = true
    block_public_policy     = true
    ignore_public_acls      = true
    restrict_public_buckets = true
  }

  dynamic "vpc_configuration" {
    for_each = each.value.vpc == null ? [] : [each.value.vpc]

    content {
      vpc_id = vpc_configuration.value.id
    }
  }

  depends_on = [aws_s3_bucket_policy.this]
}

resource "aws_s3control_access_point_policy" "this" {
  for_each = { for key, point in var.access_points : key => point if length(point.allow) + length(point.policy_statements) > 0 }

  access_point_arn = aws_s3_access_point.this[each.key].arn
  policy           = local.access_point_policies[each.key]
}
