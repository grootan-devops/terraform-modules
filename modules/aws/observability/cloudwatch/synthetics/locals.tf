locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # Canary names: 21 characters maximum, lowercase letters, digits, hyphens and underscores.
  canary_name = length(lower(local.rendered_name)) > 21 ? "${substr(lower(local.rendered_name), 0, 16)}-${substr(md5(local.rendered_name), 0, 4)}" : lower(local.rendered_name)

  artifact_path   = trimprefix(var.artifact_s3_location, "s3://")
  artifact_bucket = split("/", local.artifact_path)[0]
  artifact_prefix = trim(trimprefix(local.artifact_path, local.artifact_bucket), "/")

  artifact_bucket_arn = "arn:${data.aws_partition.current.partition}:s3:::${local.artifact_bucket}"
  artifact_object_arn = "${local.artifact_bucket_arn}/${local.artifact_prefix == "" ? "" : "${local.artifact_prefix}/"}*"

  code_object_arn = "arn:${data.aws_partition.current.partition}:s3:::${var.code.s3_bucket}/${var.code.s3_key}"

  canary_log_group_arn = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/lambda/cwsyn-${local.canary_name}-*"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)
}
