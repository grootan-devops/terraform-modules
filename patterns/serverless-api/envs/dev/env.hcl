locals {
  environment  = "dev"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "dev-api.example.com"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  website_origins    = ["http://localhost:3000"]
  pipeline_role_arns = {}

  protect               = false
  alarms                = false
  alarm_email           = null
  tracing               = false
  log_retention_in_days = 3

  table      = { max_read_units = 100, max_write_units = 100, recovery_days = 1 }
  function   = { runtime = "nodejs24.x", memory_size = 512, max_copies = null }
  throttling = { rate = 20, burst = 40 }
}
