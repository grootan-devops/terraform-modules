locals {
  environment  = "preprod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"

  pipeline_role_arns = {}
  take_jobs          = false
  run_schedules      = true

  protect                = true
  alarms                 = true
  alarm_email            = "ops@example.com"
  tracing                = true
  log_retention_in_days  = 30
  incoming_files_days    = 30
  old_file_versions_days = 30

  worker = { runtime = "python3.14", memory_size = 1024, max_copies = 20 }
}
