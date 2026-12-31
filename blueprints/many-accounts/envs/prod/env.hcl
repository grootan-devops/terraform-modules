locals {
  # What this place has. The other layers belong to other accounts or Regions.
  layers = ["base", "office", "data", "database", "app", "entrance"]

  environment  = "prod"
  account_id   = "555566667777"
  region       = "eu-west-1"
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
  address_pool = "home-prod"
  # nat_mode single_zone: one NAT gateway, and when its zone fails the shop cannot call the internet. HA: "regional", one for each zone.
  network = { cidr_block = "10.8.0.0/16", zones = ["eu-west-1a", "eu-west-1b", "eu-west-1c"], nat_mode = "single_zone" }

  # This account owns this domain.
  domain_name = "shop.example.com"

  # none: one database. first: the main one of two Regions. second: the copy of it.
  global_database = "first"
  # One instance in each Region, small: it is down while AWS replaces it. HA: copies = 2. Faster: a higher min_capacity.
  database = { copies = 1, min_capacity = 0.5, max_capacity = 16 }

  # true copies all data to the second Region.
  two_regions = true

  image_tag = "1.4.0"
  # One small copy: the shop of this Region is down while a failed copy starts again. HA: min_copies = 2 or more.
  service            = { vcpus = 0.25, memory_mib = 512, min_copies = 1, max_copies = 20, spot = false }
  behind_accelerator = true

  # A company outside of ours with its own AWS account. It gets a private way to the shop, once its endpoint is here.
  partner_account_ids  = { north-textiles = "666677778888" }
  partner_endpoint_ids = {}

  # The back office is in the same account and Region, in a network of its own.
  office_network     = { cidr_block = "10.9.0.0/16", zones = ["eu-west-1a", "eu-west-1b"] }
  office_server_type = "t4g.micro"

  # How much of its traffic each Region takes, in percent. 0 empties a Region for work on it.
  home_traffic   = 100
  second_traffic = 100
}
