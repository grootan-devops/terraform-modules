resource "aws_s3control_multi_region_access_point" "this" {
  account_id = local.account_id

  details {
    name = local.rendered_name

    public_access_block {
      block_public_acls       = true
      block_public_policy     = true
      ignore_public_acls      = true
      restrict_public_buckets = true
    }

    dynamic "region" {
      for_each = var.buckets

      content {
        bucket            = region.value.name
        bucket_account_id = region.value.account_id
      }
    }
  }

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = local.partition == "aws"
      error_message = "Multi-Region Access Points exist only in the standard partition aws, not in ${local.partition}."
    }
  }
}

resource "aws_s3control_multi_region_access_point_policy" "this" {
  account_id = local.account_id

  details {
    name   = aws_s3control_multi_region_access_point.this.details[0].name
    policy = jsonencode({ Version = "2012-10-17", Statement = local.policy_statements })
  }
}

resource "aws_s3control_multi_region_access_point_routes" "this" {
  account_id = local.account_id
  mrap       = aws_s3control_multi_region_access_point.this.arn
  region     = var.failover_region

  dynamic "route" {
    for_each = var.buckets

    content {
      bucket                  = route.value.name
      region                  = route.key
      traffic_dial_percentage = route.value.active ? 100 : 0
    }
  }

  depends_on = [aws_s3control_multi_region_access_point_policy.this]
}
