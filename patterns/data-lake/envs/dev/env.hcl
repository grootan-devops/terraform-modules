locals {
  environment  = "dev"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"

  protect               = false
  alarms                = false
  alarm_email           = null
  tracing               = false
  log_retention_in_days = 3
  landing_days          = 7
  go_back_hours         = 24
  run_triggers          = false
  max_scan_gb           = 1

  jobs = { workers = 2, flex = true }
}
