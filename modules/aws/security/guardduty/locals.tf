locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  detector_arn = "arn:${local.partition}:guardduty:${local.region}:${local.account_id}:detector/${aws_guardduty_detector.this.id}"

  guardduty_principal = [{ type = "Service", identifiers = ["guardduty.amazonaws.com"] }]

  # Statements in the storage/s3/standard policy_statements shape, scoped to this detector.
  bucket_policy_statements = {
    GuardDutyBucketLocation = {
      actions           = ["s3:GetBucketLocation"]
      resource_suffixes = [""]
      principals        = local.guardduty_principal
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "StringEquals", variable = "aws:SourceArn", values = [local.detector_arn] },
      ]
    }
    GuardDutyPutFindings = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/*"]
      principals        = local.guardduty_principal
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "StringEquals", variable = "aws:SourceArn", values = [local.detector_arn] },
      ]
    }
  }
}
