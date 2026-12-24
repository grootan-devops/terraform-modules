resource "aws_ssm_service_setting" "this" {
  for_each = local.settings

  setting_id    = each.key
  setting_value = each.value
}

resource "aws_ssm_service_setting" "default_host_management" {
  count = var.default_host_management == null ? 0 : 1

  setting_id    = "/ssm/managed-instance/default-ec2-instance-management-role"
  setting_value = split(":role/", local.host_role_arn)[1]

  depends_on = [module.host_role]
}

resource "aws_ssm_service_setting" "automation_log_group" {
  count = var.automation_logs.create ? 1 : 0

  setting_id    = "/ssm/automation/customer-script-log-group-name"
  setting_value = module.automation_log_group[0].name
}

resource "aws_ssm_service_setting" "automation_log_destination" {
  count = var.automation_logs.create ? 1 : 0

  setting_id    = "/ssm/automation/customer-script-log-destination"
  setting_value = "CloudWatch"

  depends_on = [aws_ssm_service_setting.automation_log_group]
}

resource "aws_ssm_document" "session_manager" {
  count = var.session_manager == null ? 0 : 1

  name            = "SSM-SessionManagerRunShell"
  document_type   = "Session"
  document_format = "JSON"
  tags            = merge(local.tags, { Name = "SSM-SessionManagerRunShell" })

  content = jsonencode({
    schemaVersion = "1.0"
    description   = "Document to hold regional settings for Session Manager"
    sessionType   = "Standard_Stream"

    inputs = {
      kmsKeyId                    = var.encryption == "customer_key" ? var.kms_key_arn : ""
      cloudWatchLogGroupName      = var.session_logs.create ? local.session_log_group.name : ""
      cloudWatchEncryptionEnabled = var.session_logs.create && var.encryption == "customer_key"
      cloudWatchStreamingEnabled  = true
      s3BucketName                = try(coalesce(local.session_output.bucket_name), "")
      s3KeyPrefix                 = try(coalesce(local.session_output.prefix), "")
      s3EncryptionEnabled         = true
      runAsEnabled                = var.session_manager.run_as_user != null
      runAsDefaultUser            = var.session_manager.run_as_user == null ? "" : var.session_manager.run_as_user
      idleSessionTimeout          = tostring(var.session_manager.idle_minutes)
      maxSessionDuration          = var.session_manager.max_minutes == 0 ? "" : tostring(var.session_manager.max_minutes)
      shellProfile                = { linux = "", windows = "" }
    }
  })

  depends_on = [data.aws_kms_key.this]
}

resource "aws_ssm_default_patch_baseline" "this" {
  for_each = var.default_patch_baselines

  operating_system = each.key
  baseline_id      = each.value
}
