locals {
  # What this place has. The other layers belong to other accounts or Regions.
  layers = ["organization", "central"]

  environment  = "prod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"

  # You log in to this account yourself. It makes the other accounts and the role in each of them.
  deploy_role_arn = null

  people_ready = false
}
