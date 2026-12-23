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

  # arn:<partition>:s3:::<bucket> -> <bucket>
  findings_bucket_name = split(":::", var.findings_bucket_arn)[1]

  macie_principal = [{ type = "Service", identifiers = ["macie.amazonaws.com"] }]

  # Statements in the storage/s3/standard policy_statements shape.
  bucket_policy_statements = {
    MacieBucketLocation = {
      actions           = ["s3:GetBucketLocation"]
      resource_suffixes = [""]
      principals        = local.macie_principal
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
      ]
    }
    MaciePutFindings = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/${var.findings_key_prefix}/*"]
      principals        = local.macie_principal
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
      ]
    }
  }
}
