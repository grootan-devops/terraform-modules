locals {
  environment  = "dev"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"

  protect               = false
  alarms                = false
  alarm_email           = null
  log_retention_in_days = 3
}
