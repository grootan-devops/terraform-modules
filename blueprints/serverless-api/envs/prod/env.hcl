locals {
  environment  = "prod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "api.example.com"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  website_origins    = ["https://www.example.com"]
  pipeline_role_arns = {}

  protect               = true
  alarms                = true
  alarm_email           = "ops@example.com"
  tracing               = true
  log_retention_in_days = 90

  table = { max_read_units = null, max_write_units = null, recovery_days = 35 }
  # memory_size also gives CPU: raise it, such as to 1024, when the API answers slowly.
  function   = { runtime = "nodejs24.x", memory_size = 512, max_copies = null }
  throttling = { rate = 500, burst = 1000 }
}
