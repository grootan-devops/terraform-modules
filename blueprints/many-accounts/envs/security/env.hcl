locals {
  # What this place has. The other layers belong to other accounts or Regions.
  layers = ["watch"]

  environment  = "prod"
  account_id   = "333344445555"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-333344445555"
  state_region = "eu-west-1"

  # You log in once, to the company account. Terragrunt then takes this role in the other account.
  deploy_role_arn = "arn:aws:iam::333344445555:role/OrganizationAccountAccessRole"

  lake_ready   = false
  history_days = 365
}
