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
  sample_stock           = false
  hours_without_orders   = 3
  log_retention_in_days  = 90
  old_file_versions_days = 90
  landing_days           = 90
  go_back_hours          = 720

  # What costs money by the hour.
  network = {
    cidr_block        = "10.40.0.0/16"
    zones             = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    nat_mode          = "regional"
    private_endpoints = ["ecr.api", "ecr.dkr", "logs", "secretsmanager", "sts"]
  }

  team_vpn = true
  spot     = false
  nodes    = { instance_types = ["m8g.xlarge"], min = 3, max = 30 }

  database = {
    copies       = 3
    min_capacity = 2
    max_capacity = 32
    insights     = "advanced"
    proxy        = true
  }

  search            = { always_ready = true, max_units = 16, follow_changes = true }
  label_server_type = "t4g.small"

  # Limits of what grows by itself, and is paid by use.
  cache            = { max_storage_gb = 100, max_ecpu = 100000 }
  table_limits     = { read = 10000, write = 10000 }
  functions        = { runtime = "python3.14", memory_size = 512, max_copies = 50 }
  api_limits       = { requests_per_second = 1000, at_once = 2000 }
  assistant_limits = { steps = 30, tokens = 50000 }
  jobs             = { workers = 10, flex = false }
  max_scan_gb      = 100
  finance          = { create = true, max_capacity = 64, unit_hours_per_day = 40 }
  edge_locations   = "most"

  # Versions. Raise them one environment after the other.
  kubernetes_version = "1.36"
  model              = "eu.anthropic.claude-sonnet-5-5"
  tax_export_image   = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/tax-export:1.0.0"
}
