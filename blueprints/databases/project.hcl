locals {
  application = "shop"

  # What your projects need. Take a word out, and it is not made. The README says which data fits which word.
  # Never take out a word that already has data: that deletes it.
  uses = ["postgres", "postgres-proxy", "documents", "graph", "memory", "items", "wide-tables", "search"]

  # AWS services that the apps call. The network has no way to the internet, so each one needs a private endpoint.
  # secretsmanager and sts are also for you, when you make users and take the admin role of the search. Containers need ecr.api and ecr.dkr. Never add elasticache: AWS says that it breaks the cache of items.
  private_endpoints = ["logs", "secretsmanager", "sts"]

  # Keys of the table items. They can never change.
  items_keys = { partition = "pk", sort = "sk" }

  # Tables of wide-tables. A table that you take out or rename is deleted.
  wide_tables = {
    events = {
      columns        = { device_id = "text", happened_at = "timestamp", kind = "text", value = "double" }
      partition_key  = ["device_id"]
      clustering_key = [{ name = "happened_at", order = "DESC" }]
    }
  }
}
