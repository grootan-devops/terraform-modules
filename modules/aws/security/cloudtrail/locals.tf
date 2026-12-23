locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Built from the name and the Region, not from aws_cloudtrail.this, so the bucket policy
  # can be created before the trail without a dependency cycle.
  trail_arn = "arn:${data.aws_partition.current.partition}:cloudtrail:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:trail/${local.rendered_name}"

  key_prefix = var.s3_key_prefix == null ? "" : "${var.s3_key_prefix}/"

  data_resources = merge(
    length(var.data_events.s3_object_bucket_arns) > 0 ? {
      s3 = { type = "AWS::S3::Object", values = var.data_events.s3_object_bucket_arns }
    } : {},
    length(var.data_events.lambda_function_arns) > 0 ? {
      lambda = { type = "AWS::Lambda::Function", values = var.data_events.lambda_function_arns }
    } : {},
  )

  cloudtrail_principal = [{ type = "Service", identifiers = ["cloudtrail.amazonaws.com"] }]

  # Statements in the storage/s3/standard policy_statements shape. The caller passes them to that module.
  bucket_policy_statements = {
    CloudTrailAclCheck = {
      actions           = ["s3:GetBucketAcl"]
      resource_suffixes = [""]
      principals        = local.cloudtrail_principal
      conditions = [
        { test = "StringEquals", variable = "aws:SourceArn", values = [local.trail_arn] },
      ]
    }
    CloudTrailWrite = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/${local.key_prefix}AWSLogs/${data.aws_caller_identity.current.account_id}/*"]
      principals        = local.cloudtrail_principal
      conditions = [
        { test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] },
        { test = "StringEquals", variable = "aws:SourceArn", values = [local.trail_arn] },
      ]
    }
  }
}
