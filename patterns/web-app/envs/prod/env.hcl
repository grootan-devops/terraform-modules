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
  container_insights     = "enhanced"

  network = {
    cidr_block = "10.40.0.0/16"
    zones      = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    nat_mode   = "regional"
  }

  database = {
    copies                = 2
    min_capacity          = 2
    max_capacity          = 16
    backup_retention_days = 35
    insights              = "advanced"
  }

  service = {
    vcpus      = 1
    memory_mib = 2048
    min_copies = 3
    max_copies = 20
    spot       = false
  }
}
