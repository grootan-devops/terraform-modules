locals {
  # What this place has. The other layers belong to other accounts or Regions.
  layers = ["base", "data", "database", "app"]

  environment  = "dev"
  account_id   = "444455556666"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-444455556666"
  state_region = "eu-west-1"

  # You log in once, to the company account. Terragrunt then takes this role in the other account.
  deploy_role_arn = "arn:aws:iam::444455556666:role/OrganizationAccountAccessRole"

  members_ready         = false
  protect               = false
  alarms                = false
  alarm_email           = null
  log_retention_in_days = 3
  backup_days           = 7

  # The range comes from this pool of the network account.
  address_pool = "home-dev"
  network      = { cidr_block = "10.4.0.0/16", zones = ["eu-west-1a", "eu-west-1b"], nat_mode = "single_zone" }

  # This account owns this domain.
  domain_name = "dev-shop.example.com"

  # none: one database. first: the main one of two Regions. second: the copy of it.
  global_database = "none"
  database        = { copies = 1, min_capacity = 0, max_capacity = 2 }

  # true copies all data to the second Region.
  two_regions = false

  image_tag          = "1.5.0-dev"
  service            = { vcpus = 0.25, memory_mib = 512, min_copies = 1, max_copies = 2, spot = true }
  behind_accelerator = false
}
