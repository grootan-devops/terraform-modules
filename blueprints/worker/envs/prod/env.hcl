locals {
  environment  = "prod"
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
  log_retention_in_days  = 90
  incoming_files_days    = 30
  old_file_versions_days = 90

  # memory_size also gives CPU: raise it, such as to 1024, when a job takes too long or runs out of memory.
  worker = { runtime = "python3.14", memory_size = 512, max_copies = 50 }
}
