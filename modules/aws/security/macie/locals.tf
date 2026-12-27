locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  account_id    = data.aws_caller_identity.current.account_id

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  job_buckets = {
    for name, job in var.jobs : name => merge(job.buckets_of_accounts, { for account in [local.account_id] : account => distinct(concat(job.buckets, lookup(job.buckets_of_accounts, account, []))) if length(job.buckets) > 0 })
  }

  job_bucket_rules = {
    for name, job in var.jobs : name => concat(
      [for key, value in job.bucket_tags : { tag = { key = key, value = value }, property = null }],
      [for values in [job.bucket_accounts] : { tag = null, property = { key = "ACCOUNT_ID", values = sort(values) } } if length(values) > 0],
      [for values in [job.bucket_access] : { tag = null, property = { key = "S3_BUCKET_EFFECTIVE_PERMISSION", values = sort([for value in values : upper(value)]) } } if length(values) > 0],
      [for values in [job.bucket_sharing] : { tag = null, property = { key = "S3_BUCKET_SHARED_ACCESS", values = sort([for value in values : upper(value)]) } } if length(values) > 0],
    )
  }

  job_includes = {
    for name, job in var.jobs : name => concat(
      [for values in [job.prefixes] : { key = "OBJECT_KEY", comparator = "STARTS_WITH", values = values } if length(values) > 0],
      [for values in [job.extensions] : { key = "OBJECT_EXTENSION", comparator = "EQ", values = values } if length(values) > 0],
    )
  }

  job_excludes = {
    for name, job in var.jobs : name => concat(
      [for values in [job.skip_prefixes] : { key = "OBJECT_KEY", comparator = "STARTS_WITH", values = values } if length(values) > 0],
      [for values in [job.skip_extensions] : { key = "OBJECT_EXTENSION", comparator = "EQ", values = values } if length(values) > 0],
    )
  }

  bucket_policy_statements = {
    MacieLocation = {
      principals        = [{ type = "Service", identifiers = ["macie.amazonaws.com"] }]
      actions           = ["s3:GetBucketLocation"]
      resource_suffixes = [""]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }

    MacieWrite = {
      principals        = [{ type = "Service", identifiers = ["macie.amazonaws.com"] }]
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/*"]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }

  alert_types = {
    personal_data  = "SensitiveData:"
    bucket_setting = "Policy:"
  }
}
