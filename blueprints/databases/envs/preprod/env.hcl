locals {
  environment  = "preprod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"

  protect               = true
  alarms                = true
  alarm_email           = "ops@example.com"
  log_retention_in_days = 30
  backup_days           = 14

  # Roles that may take the admin role of the search, and give rights to others there.
  search_admin_arns = ["arn:aws:iam::111122223333:role/platform-engineer"]

  network = {
    cidr_block     = "10.30.0.0/16"
    zones          = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    endpoint_zones = 1
  }

  postgres = {
    instance_class = "db.t4g.micro"
    standby        = false
    storage_gb     = 20
    insights       = "standard"
  }

  documents = {
    copies       = 1
    min_capacity = 0.5
    max_capacity = 16
    insights     = false
  }

  graph = {
    copies       = 1
    min_capacity = 1
    max_capacity = 16
  }

  memory = {
    node_type = "db.t4g.small"
    shards    = 1
    replicas  = 0
  }

  items_cache = {
    node_type = "dax.t3.small"
    nodes     = 1
  }

  search = {
    node_type  = "m7g.medium.search"
    zones      = 1
    disk_gib   = 10
    own_leader = false
    standby    = false
  }
}
