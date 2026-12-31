locals {
  environment  = "prod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "shop.example.com"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  # The file of the admin page in the bucket for releases. Upload it before you apply the layer web.
  admin_release      = "admin/1.4.0.zip"
  pipeline_role_arns = {}

  protect               = true
  alarms                = true
  alarm_email           = "ops@example.com"
  tracing               = true
  log_retention_in_days = 90

  network = {
    cidr_block = "10.40.0.0/16"
    zones      = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    # Zones with a paid private door to the database. 1: when that zone fails, the API reaches no database. HA: 2 or 3.
    endpoint_zones = 1
  }

  # at is the time in UTC. AWS cannot back up a database that sleeps, so choose a time when somebody works.
  backup = { at = "12:00", keep_days = 35 }

  # memory_size also gives CPU: raise it, such as to 1024, when the API answers slowly.
  function = { runtime = "nodejs24.x", memory_size = 512, max_copies = null }
  admin    = { runtime = "nodejs24.x", max_copies = 10, requests_per_second = 500 }
}
