locals {
  environment  = "prod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"

  protect               = true
  alarms                = true
  alarm_email           = "ops@example.com"
  tracing               = true
  log_retention_in_days = 90
  landing_days          = 90
  go_back_hours         = 720
  run_triggers          = true
  max_scan_gb           = 100

  jobs = { workers = 10, flex = false }
}
