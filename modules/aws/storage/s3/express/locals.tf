locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  base_name     = coalesce(var.bucket_name, local.rendered_name)
  bucket_name   = "${local.base_name}--${var.zone_id}--x-s3"
  account_id    = data.aws_caller_identity.current.account_id

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  cleans_up = var.retention.delete_after_days != null || var.retention.abort_uploads_after_days > 0 || length(var.lifecycle_rules) > 0

  lifecycle_filters = {
    for label, rule in var.lifecycle_rules : label => { simple = length([for part in [rule.prefix, rule.larger_than_bytes, rule.smaller_than_bytes] : part if part != null]) <= 1 }
  }

  allow_statements = {
    for owner, allows in merge({ bucket = var.allow }, { for label, point in var.access_points : "point/${label}" => point.allow }) : owner => [
      for label, allow in allows : merge(
        {
          Sid       = "Allow${replace(title(replace(label, "-", " ")), " ", "")}"
          Effect    = "Allow"
          Principal = { AWS = sort(allow.principal_arns) }
          Action    = ["s3express:CreateSession"]
          Resource  = owner == "bucket" ? [aws_s3_directory_bucket.this.arn] : [aws_s3_access_point.this[trimprefix(owner, "point/")].arn]
        },
        { for mode in ["ReadOnly"] : "Condition" => { StringEquals = { "s3express:SessionMode" = [mode] } } if allow.access == "read" },
      )
    ]
  }

  bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid       = "OnlyNewTls"
        Effect    = "Deny"
        Principal = { AWS = ["*"] }
        Action    = ["s3express:CreateSession"]
        Resource  = [aws_s3_directory_bucket.this.arn]
        Condition = { NumericLessThan = { "s3express:TlsVersion" = [var.min_tls_version] } }
      }],
      [for used in [local.cleans_up] : {
        Sid       = "AllowCleanUp"
        Effect    = "Allow"
        Principal = { Service = ["lifecycle.s3.amazonaws.com"] }
        Action    = ["s3express:CreateSession"]
        Resource  = [aws_s3_directory_bucket.this.arn]
        Condition = { StringEquals = { "s3express:SessionMode" = ["ReadWrite"] } }
      } if used],
      [for used in [length(var.access_points) > 0] : {
        Sid       = "LetAccessPointsDecide"
        Effect    = "Allow"
        Principal = { AWS = ["*"] }
        Action    = ["s3express:CreateSession"]
        Resource  = [aws_s3_directory_bucket.this.arn]
        Condition = { StringEquals = { "s3express:DataAccessPointAccount" = [local.account_id] } }
      } if used],
      local.allow_statements["bucket"],
    )
  })

  access_policy_json = {
    for level in ["reader", "writer"] : level => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [merge(
          {
            Sid      = "UseBucket"
            Effect   = "Allow"
            Action   = ["s3express:CreateSession"]
            Resource = [aws_s3_directory_bucket.this.arn]
          },
          { for mode in ["ReadOnly"] : "Condition" => { StringEquals = { "s3express:SessionMode" = [mode] } } if level == "reader" },
        )],
        [for key in data.aws_kms_key.this : {
          Sid      = "UseKey"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
          Resource = [key.arn]
        }],
      )
    })
  }

  possible_alarms = {
    server_errors      = { metric = "5xxErrors", multiply = 1, divide = 100, threshold = 5, text = "More than the given percent of the requests to ${local.bucket_name} fail in S3. Let the app try again, and look at the AWS Health Dashboard." }
    client_errors      = { metric = "4xxErrors", multiply = 1, divide = 100, threshold = 25, text = "Many requests to ${local.bucket_name} are refused. Look for missing rights, wrong names of files or an ended session." }
    first_byte_latency = { metric = "FirstByteLatency", multiply = 1, divide = 1, threshold = null, text = "${local.bucket_name} answers slowly. Look if the clients run in the zone ${var.zone_id}." }
    bucket_size        = { metric = "BucketSizeBytes", multiply = 1073741824, divide = 1, threshold = null, text = "${local.bucket_name} has grown over the size you expect, and Express costs much for each GB. Set retention or lifecycle_rules." }
  }

  alarm_keys = [for key, alarm in local.possible_alarms : key if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))]

  request_metrics = length(setintersection(local.alarm_keys, ["server_errors", "client_errors", "first_byte_latency"])) > 0

  alarms = {
    for key in local.alarm_keys : key => {
      description         = local.possible_alarms[key].text
      namespace           = "AWS/S3"
      metric_name         = local.possible_alarms[key].metric
      dimensions          = merge({ BucketName = aws_s3_directory_bucket.this.bucket }, { for id in ["EntireBucket"] : "FilterId" => id if key != "bucket_size" })
      statistic           = key == "first_byte_latency" ? null : "Average"
      extended_statistic  = key == "first_byte_latency" ? "p99" : null
      period              = key == "bucket_size" ? 86400 : 300
      evaluation_periods  = key == "bucket_size" ? 1 : 3
      datapoints_to_alarm = key == "bucket_size" ? 1 : 3
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, local.possible_alarms[key].threshold) * local.possible_alarms[key].multiply / local.possible_alarms[key].divide
      treat_missing_data  = "notBreaching"
    }
  }
}
