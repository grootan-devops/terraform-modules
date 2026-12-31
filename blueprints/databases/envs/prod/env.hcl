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
    # Zones with a paid private endpoint. 1: when that zone fails, apps reach no AWS service through them. HA: 2 or 3.
    endpoint_zones = 1
  }

  # One small server or node of each. When it or its zone fails, that database is down until AWS has a new one. Backups and
  # point-in-time recovery stay as they are.
  postgres = {
    # Small and slow under load. Faster: db.r8g.large.
    instance_class = "db.t4g.micro"
    # false: down while AWS repairs the server or its zone. HA: true, a second server in another zone.
    standby    = false
    storage_gb = 20
    insights   = "standard"
  }

  documents = {
    # 1: no writes and no reads until AWS has a new instance. HA: 2, one in another zone takes over.
    copies = 1
    # To see which queries make the load: insights = true, which needs min_capacity = 2.
    min_capacity = 0.5
    max_capacity = 32
    insights     = false
  }

  graph = {
    # 1: no writes and no reads until AWS has a new instance. HA: 2, one in another zone takes over.
    copies = 1
    # Raise it when queries are slow after quiet times. It is paid all the time.
    min_capacity = 1
    max_capacity = 32
  }

  memory = {
    node_type = "db.t4g.small"
    shards    = 1
    # 0: no writes while AWS replaces a failed node. HA: 1 or 2, in other zones.
    replicas = 0
  }

  items_cache = {
    node_type = "dax.t3.small"
    # 1: the cache is gone when the node or its zone fails. HA: 3, with a type such as dax.r7i.large.
    nodes = 1
  }

  search = {
    node_type = "m7g.medium.search"
    # 1 zone: no search while the server or its zone fails. HA: zones = 3, own_leader = true, a type such as r7g.large.search,
    # and standby = true so that nobody feels the loss of a zone.
    zones      = 1
    disk_gib   = 10
    own_leader = false
    standby    = false
  }
}
