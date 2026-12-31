locals {
  environment  = "dev"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"

  pipeline_role_arns = {}
  take_jobs          = false
  run_schedules      = false

  protect                = false
  alarms                 = false
  alarm_email            = null
  tracing                = false
  log_retention_in_days  = 3
  incoming_files_days    = 3
  old_file_versions_days = 7

  worker = { runtime = "python3.14", memory_size = 512, max_copies = 2 }
}
