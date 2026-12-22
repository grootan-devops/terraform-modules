# S3 checks every destination when the notification configuration is written, so each function
# must already allow s3.amazonaws.com to invoke it for this bucket.
resource "aws_lambda_permission" "this" {
  for_each = var.notifications.create ? var.notifications.lambda_functions : {}

  # A short hash of the bucket name keeps the ID unique when several buckets invoke one function
  # and within the 100-character limit.
  statement_id   = "AllowS3Invoke-${substr(md5(local.bucket_name), 0, 8)}-${each.key}"
  action         = "lambda:InvokeFunction"
  principal      = "s3.amazonaws.com"
  function_name  = join(":", slice(split(":", each.value.arn), 0, 7))
  qualifier      = length(split(":", each.value.arn)) > 7 ? split(":", each.value.arn)[7] : null
  source_arn     = local.bucket_arn
  source_account = local.account_id

  lifecycle {
    precondition {
      condition     = split(":", each.value.arn)[4] == local.account_id && split(":", each.value.arn)[3] == local.region
      error_message = "notifications.lambda_functions.${each.key} is ${each.value.arn}. Allowed: a function in this account (${local.account_id}) and the bucket's Region (${local.region})."
    }
  }
}
