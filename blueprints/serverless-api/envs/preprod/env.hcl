locals {
  environment  = "preprod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "preprod-api.example.com"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  website_origins    = ["https://preprod.example.com"]
  pipeline_role_arns = {}

  protect               = true
  alarms                = true
  alarm_email           = "ops@example.com"
  tracing               = true
  log_retention_in_days = 30

  table      = { max_read_units = null, max_write_units = null, recovery_days = 35 }
  function   = { runtime = "nodejs24.x", memory_size = 1024, max_copies = null }
  throttling = { rate = 500, burst = 1000 }
}
