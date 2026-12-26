locals {
  environment  = "uat"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "uat-api.example.com"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  website_origins    = ["https://uat.example.com"]
  pipeline_role_arns = {}

  protect               = true
  alarms                = true
  alarm_email           = "ops@example.com"
  tracing               = true
  log_retention_in_days = 14

  table      = { max_read_units = 500, max_write_units = 500, recovery_days = 7 }
  function   = { runtime = "nodejs24.x", memory_size = 1024, max_copies = null }
  throttling = { rate = 100, burst = 200 }
}
