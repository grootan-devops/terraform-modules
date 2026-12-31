locals {
  environment  = "uat"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "uat-shop.example.com"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  # The file of the admin page in the bucket for releases. Upload it before you apply the layer web.
  admin_release      = "admin/1.4.1.zip"
  pipeline_role_arns = {}

  protect               = true
  alarms                = true
  alarm_email           = "ops@example.com"
  tracing               = true
  log_retention_in_days = 14

  network = {
    cidr_block     = "10.20.0.0/16"
    zones          = ["eu-west-1a", "eu-west-1b"]
    endpoint_zones = 1
  }

  # at is the time in UTC. AWS cannot back up a database that sleeps, so choose a time when somebody works.
  backup = { at = "12:00", keep_days = 7 }

  function = { runtime = "nodejs24.x", memory_size = 512, max_copies = null }
  admin    = { runtime = "nodejs24.x", max_copies = 2, requests_per_second = 100 }
}
