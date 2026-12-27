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
    cidr_block = "10.30.0.0/16"
    zones      = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
  }

  postgres = {
    instance_class = "db.r8g.large"
    standby        = true
    storage_gb     = 100
    insights       = "advanced"
  }

  documents = {
    copies       = 2
    min_capacity = 2
    max_capacity = 16
    insights     = true
  }

  graph = {
    copies       = 2
    min_capacity = 1
    max_capacity = 16
  }

  memory = {
    node_type = "db.r7g.large"
    shards    = 1
    replicas  = 1
  }

  items_cache = {
    node_type = "dax.r7i.large"
    nodes     = 3
  }

  search = {
    node_type  = "r7g.large.search"
    zones      = 3
    disk_gib   = 50
    own_leader = true
    standby    = false
  }
}
