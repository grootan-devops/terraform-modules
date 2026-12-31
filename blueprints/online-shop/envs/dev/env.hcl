locals {
  environment  = "dev"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "dev-shop.example.com"

  hosted_zone = {
    id   = "Z0123456789ABCDEFGHIJ"
    name = "example.com"
  }

  # The second steps: see project.hcl.
  mail_ready        = false
  connect_warehouse = false
  code_released     = false

  # Who gets messages, and which roles of people and pipelines get in.
  alarm_email          = null
  purchasing_email     = null
  cluster_admin_arns   = { platform = "arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/eu-west-1/AWSReservedSSO_PlatformAdmin_0123456789abcdef" }
  shop_team_arns       = { pipeline = "arn:aws:iam::111122223333:role/shop-pipeline" }
  analyst_role_arns    = {}
  pipeline_role_arns   = {}
  supplier_api_key_ids = {}

  # How careful we are.
  protect                = false
  alarms                 = false
  tracing                = false
  backup_days            = 7
  test_restores          = false
  check_resilience       = false
  hours_without_orders   = 24
  log_retention_in_days  = 3
  old_file_versions_days = 7
  landing_days           = 7
  go_back_hours          = 24

  # What costs money by the hour.
  network = {
    cidr_block        = "10.10.0.0/16"
    zones             = ["eu-west-1a", "eu-west-1b"]
    endpoint_zones    = 1
    nat_mode          = "single_zone"
    private_endpoints = []
  }

  team_vpn = false
  spot     = true
  nodes    = { instance_types = ["t4g.large", "m7g.large", "m8g.large"], min = 1, max = 3 }

  database = {
    copies       = 1
    min_capacity = 0
    max_capacity = 2
    insights     = "standard"
    proxy        = false
  }

  search            = { always_ready = false, max_units = 2, follow_changes = false }
  label_server_type = "t4g.micro"

  # Limits of what grows by itself, and is paid by use.
  cache            = { max_storage_gb = 1, max_ecpu = 1000 }
  table_limits     = { read = 100, write = 100 }
  functions        = { runtime = "python3.14", memory_size = 256, max_copies = 2 }
  api_limits       = { requests_per_second = 20, at_once = 40 }
  assistant_limits = { steps = 10, tokens = 20000 }
  jobs             = { workers = 2, flex = true }
  max_scan_gb      = 10
  finance          = { create = false, base_capacity = 4, max_capacity = 16, unit_hours_per_day = 8 }
  edge_locations   = "cheapest"

  # Versions. Raise them one environment after the other.
  kubernetes_version = "1.36"
  model              = "eu.anthropic.claude-sonnet-5-5"
  tax_export_image   = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/tax-export:1.0.0"
}
