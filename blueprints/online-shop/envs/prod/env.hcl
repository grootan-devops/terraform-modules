locals {
  environment  = "prod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "shop.example.com"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  # The second steps: see project.hcl.
  mail_ready        = false
  connect_warehouse = false
  code_released     = false

  # Who gets messages, and which roles of people and pipelines get in.
  alarm_email          = "ops@example.com"
  purchasing_email     = "purchasing@example.com"
  cluster_admin_arns   = { platform = "arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/eu-west-1/AWSReservedSSO_PlatformAdmin_0123456789abcdef" }
  shop_team_arns       = { pipeline = "arn:aws:iam::111122223333:role/shop-pipeline" }
  analyst_role_arns    = { data-team = "arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/eu-west-1/AWSReservedSSO_DataTeam_0123456789abcdef" }
  pipeline_role_arns   = {}
  supplier_api_key_ids = {}

  # How careful we are.
  protect                = true
  alarms                 = true
  tracing                = true
  backup_days            = 35
  test_restores          = true
  check_resilience       = true
  hours_without_orders   = 3
  log_retention_in_days  = 90
  old_file_versions_days = 90
  landing_days           = 90
  go_back_hours          = 720

  # What costs money by the hour.
  network = {
    cidr_block = "10.40.0.0/16"
    zones      = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    # Zones with paid private ways: endpoints, the VPN for the team, DNS to the warehouse (always 2). 1: when that zone fails, they are gone.
    # HA: 2 or 3.
    endpoint_zones = 1
    # One NAT gateway: when its zone fails, nothing in the network calls the internet. HA: "regional", one for each zone.
    nat_mode          = "single_zone"
    private_endpoints = ["ecr.api", "ecr.dkr", "logs", "secretsmanager", "sts"]
  }

  team_vpn = true
  spot     = false
  # One server: the shop is down while AWS replaces it or its zone is down. HA: min = 3, one in each zone. Faster: such as m8g.xlarge.
  nodes = { instance_types = ["t4g.large", "m7g.large", "m8g.large"], min = 1, max = 30 }

  database = {
    # 1: no database while AWS replaces the instance or its zone is down. HA: 2 or 3, others in other zones take over.
    copies = 1
    # 0.5 is the least with the proxy, which keeps the database awake. Faster: 2 or more.
    min_capacity = 0.5
    max_capacity = 32
    insights     = "standard"
    proxy        = true
  }

  # always_ready false: the first search after a quiet time waits. Faster: true, which pays for 2 units all the time.
  search            = { always_ready = false, max_units = 16, follow_changes = true }
  label_server_type = "t4g.micro"

  # Limits of what grows by itself, and is paid by use.
  cache            = { max_storage_gb = 100, max_ecpu = 100000 }
  table_limits     = { read = 10000, write = 10000 }
  functions        = { runtime = "python3.14", memory_size = 256, max_copies = 50 }
  api_limits       = { requests_per_second = 1000, at_once = 2000 }
  assistant_limits = { steps = 30, tokens = 50000 }
  jobs             = { workers = 2, flex = false }
  max_scan_gb      = 100
  finance          = { create = true, base_capacity = 4, max_capacity = 64, unit_hours_per_day = 40 }
  # "cheapest": users far from Europe and North America wait longer. Faster for them: "most".
  edge_locations = "cheapest"

  # Versions. Raise them one environment after the other.
  kubernetes_version = "1.36"
  model              = "eu.anthropic.claude-sonnet-5-5"
  tax_export_image   = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/tax-export:1.0.0"
}
