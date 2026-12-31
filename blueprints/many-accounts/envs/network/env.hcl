locals {
  # What this place has. The other layers belong to other accounts or Regions.
  layers = ["hub", "services", "names"]

  environment  = "prod"
  account_id   = "222233334444"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-222233334444"
  state_region = "eu-west-1"

  # You log in once, to the company account. Terragrunt then takes this role in the other account.
  deploy_role_arn = "arn:aws:iam::222233334444:role/OrganizationAccountAccessRole"

  members_ready         = false
  alarm_email           = "network@example.com"
  log_retention_in_days = 30

  # endpoint_zones 1: the shared private endpoints are in one zone, and when it fails no account reaches them. HA: 2 or 3.
  network = { cidr_block = "10.0.0.0/16", zones = ["eu-west-1a", "eu-west-1b", "eu-west-1c"], endpoint_zones = 1 }
}
