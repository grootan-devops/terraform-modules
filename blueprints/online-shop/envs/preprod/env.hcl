locals {
  environment  = "preprod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"
  domain_name  = "preprod-shop.example.com"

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
  backup_days            = 14
  test_restores          = false
  check_resilience       = false
  hours_without_orders   = 24
  log_retention_in_days  = 30
  old_file_versions_days = 30
  landing_days           = 30
  go_back_hours          = 168

  # What costs money by the hour.
  network = {
    cidr_block        = "10.30.0.0/16"
    zones             = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    endpoint_zones    = 1
    nat_mode          = "single_zone"
    private_endpoints = ["ecr.api", "ecr.dkr", "logs", "secretsmanager", "sts"]
  }

  team_vpn = true
  spot     = false
  nodes    = { instance_types = ["t4g.large", "m7g.large", "m8g.large"], min = 1, max = 6 }

  database = {
    copies       = 1
    min_capacity = 0.5
    max_capacity = 8
    insights     = "standard"
    proxy        = true
  }

  search            = { always_ready = false, max_units = 4, follow_changes = true }
  label_server_type = "t4g.micro"

  # Limits of what grows by itself, and is paid by use.
  cache            = { max_storage_gb = 20, max_ecpu = 20000 }
  table_limits     = { read = 2000, write = 2000 }
  functions        = { runtime = "python3.14", memory_size = 256, max_copies = 20 }
  api_limits       = { requests_per_second = 200, at_once = 400 }
  assistant_limits = { steps = 30, tokens = 50000 }
  jobs             = { workers = 2, flex = false }
  max_scan_gb      = 100
  finance          = { create = true, base_capacity = 4, max_capacity = 32, unit_hours_per_day = 20 }
  edge_locations   = "cheapest"

  # Versions. Raise them one environment after the other.
  kubernetes_version = "1.36"
  model              = "eu.anthropic.claude-sonnet-5-5"
  tax_export_image   = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/tax-export:1.0.0"
}
