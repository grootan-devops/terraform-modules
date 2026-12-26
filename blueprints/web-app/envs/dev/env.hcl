locals {
  environment  = "dev"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "dev-shop.example.com"
  image        = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/web:1.5.0-dev"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  protect                = false
  alarms                 = false
  alarm_email            = null
  log_retention_in_days  = 3
  old_file_versions_days = 7
  container_insights     = "off"

  network = {
    cidr_block = "10.10.0.0/16"
    zones      = ["eu-west-1a", "eu-west-1b"]
    nat_mode   = "single_zone"
  }

  database = {
    copies                = 1
    min_capacity          = 0
    max_capacity          = 2
    backup_retention_days = 1
    insights              = "standard"
  }

  service = {
    vcpus      = 0.25
    memory_mib = 512
    min_copies = 1
    max_copies = 2
    spot       = true
  }
}
