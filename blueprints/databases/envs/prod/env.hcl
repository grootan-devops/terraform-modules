locals {
  environment  = "prod"
  account_id   = "111122223333"
  region       = "eu-west-1"
  state_bucket = "shop-terraform-state-111122223333"
  state_region = "eu-west-1"

  protect               = true
  alarms                = true
  alarm_email           = "ops@example.com"
  log_retention_in_days = 90
  backup_days           = 35

  # Roles that may take the admin role of the search, and give rights to others there.
  search_admin_arns = ["arn:aws:iam::111122223333:role/platform-engineer"]

  network = {
    cidr_block = "10.40.0.0/16"
    zones      = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
  }

  postgres = {
    instance_class = "db.r8g.large"
    standby        = true
    storage_gb     = 200
    insights       = "advanced"
  }

  documents = {
    copies       = 2
    min_capacity = 2
    max_capacity = 32
    insights     = true
  }

  graph = {
    copies       = 2
    min_capacity = 2
    max_capacity = 32
  }

  memory = {
    node_type = "db.r7g.large"
    shards    = 1
    replicas  = 2
  }

  items_cache = {
    node_type = "dax.r7i.large"
    nodes     = 3
  }

  search = {
    node_type  = "r7g.large.search"
    zones      = 3
    disk_gib   = 100
    own_leader = true
    standby    = true
  }
}
