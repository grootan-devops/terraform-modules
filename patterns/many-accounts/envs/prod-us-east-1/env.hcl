locals {
  # What this place has. The other layers belong to other accounts or Regions.
  layers = ["base", "database", "app"]

  environment  = "prod"
  account_id   = "555566667777"
  region       = "us-east-1"
  state_bucket = "shop-terraform-state-555566667777"
  state_region = "eu-west-1"

  # You log in once, to the company account. Terragrunt then takes this role in the other account.
  deploy_role_arn = "arn:aws:iam::555566667777:role/OrganizationAccountAccessRole"

  members_ready         = false
  protect               = true
  alarms                = true
  alarm_email           = "ops@example.com"
  log_retention_in_days = 90
  backup_days           = 35

  # The range comes from this pool of the network account.
  address_pool = "second-prod"
  network      = { cidr_block = "10.40.0.0/16", zones = ["us-east-1a", "us-east-1b", "us-east-1c"], nat_mode = "regional" }

  # none: one database. first: the main one of two Regions. second: the copy of it.
  global_database = "second"
  database        = { copies = 2, min_capacity = 1, max_capacity = 16 }

  image_tag          = "1.4.0"
  service            = { vcpus = 1, memory_mib = 2048, min_copies = 2, max_copies = 20, spot = false }
  behind_accelerator = true
}
