locals {
  environment  = "prod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "shop.example.com"
  image        = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/web:1.4.0"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  protect                = true
  alarms                 = true
  alarm_email            = "ops@example.com"
  log_retention_in_days  = 90
  old_file_versions_days = 90
  container_insights     = "basic"

  network = {
    cidr_block = "10.40.0.0/16"
    zones      = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    # One NAT gateway: when its zone fails, the app cannot call anything on the internet. HA: "regional", one for each zone.
    nat_mode = "single_zone"
  }

  database = {
    # 1: no database while AWS replaces the instance or its zone is down. HA: 2, the second in another zone takes over.
    copies = 1
    # 0 pauses it without connections, and the next one waits about 15 seconds. Faster: 0.5 or more never pauses.
    min_capacity          = 0
    max_capacity          = 16
    backup_retention_days = 35
    insights              = "standard"
  }

  service = {
    # The smallest copy. Raise both when the app is slow or runs out of memory.
    vcpus      = 0.25
    memory_mib = 512
    # 1 copy: the app is down while a failed copy starts again. HA: 2 or more, in different zones.
    min_copies = 1
    max_copies = 20
    spot       = false
  }
}
