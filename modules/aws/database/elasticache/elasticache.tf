resource "aws_elasticache_subnet_group" "this" {
  count = local.serverless ? 0 : 1

  name        = "${local.cluster_name}-sng"
  description = "Subnets of the cache ${local.cluster_name}"
  subnet_ids  = var.subnet_ids
  tags        = local.tags
}

resource "aws_elasticache_parameter_group" "this" {
  count = local.serverless || local.joined ? 0 : 1

  name        = "${local.cluster_name}-${replace(local.family, ".", "-")}${local.sharded_engine ? "-cluster" : ""}"
  family      = local.family
  description = "Settings of the cache ${local.cluster_name}"
  tags        = local.tags

  dynamic "parameter" {
    for_each = merge(var.parameters, local.sharded_engine ? { cluster-enabled = "yes" } : {})

    content {
      name  = parameter.key
      value = parameter.value
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

#trivy:ignore:AWS-0045
#trivy:ignore:AWS-0051
resource "aws_elasticache_replication_group" "this" {
  count = local.serverless || local.memcached ? 0 : 1

  replication_group_id        = local.cluster_name
  description                 = local.description
  global_replication_group_id = local.joined ? var.global.id : null
  engine                      = local.joined ? null : var.engine
  engine_version              = var.engine_version
  node_type                   = local.global_first && !local.first_apply ? null : var.node_type
  data_tiering_enabled        = local.data_tiering ? true : null
  durability                  = var.durability
  parameter_group_name        = one(aws_elasticache_parameter_group.this[*].name)
  port                        = local.port
  cluster_mode                = local.joined ? null : var.cluster_mode
  num_cache_clusters          = local.sharded ? null : 1 + local.replicas
  num_node_groups             = !local.sharded || local.joined || local.shards_managed && !local.first_apply ? null : local.shards
  replicas_per_node_group     = !local.sharded || local.replicas_managed && !local.first_apply ? null : local.replicas
  automatic_failover_enabled  = local.sharded || local.replicas > 0
  multi_az_enabled            = local.replicas > 0
  subnet_group_name           = aws_elasticache_subnet_group.this[0].name
  security_group_ids          = var.security_group_ids
  network_type                = var.network_type
  ip_discovery                = local.ip_discovery
  at_rest_encryption_enabled  = local.joined ? null : true
  kms_key_id                  = var.kms_key_arn
  transit_encryption_enabled  = local.joined ? null : true
  transit_encryption_mode     = local.joined ? null : "required"
  user_group_ids              = [local.create_user_group ? aws_elasticache_user_group.this[0].user_group_id : var.user_group_id]
  snapshot_retention_limit    = coalesce(var.backup_retention_days, 1)
  snapshot_window             = var.backup_window
  final_snapshot_identifier   = coalesce(var.final_snapshot, true) ? "${local.cluster_name}-final-${substr(terraform_data.created.id, 0, 8)}" : null
  snapshot_name               = try(var.restore.snapshot_name, null)
  snapshot_arns               = try(var.restore.s3_arns, null)
  maintenance_window          = var.maintenance_window
  auto_minor_version_upgrade  = false
  apply_immediately           = var.apply_immediately
  notification_topic_arn      = var.notification_topic_arn
  tags                        = local.tags

  dynamic "log_delivery_configuration" {
    for_each = local.log_types

    content {
      log_type         = "${log_delivery_configuration.value}-log"
      log_format       = "json"
      destination_type = "cloudwatch-logs"
      destination      = module.log_group[log_delivery_configuration.value].name
    }
  }

  lifecycle {
    create_before_destroy = true

    ignore_changes = [
      data_tiering_enabled,
      durability,
      kms_key_id,
      network_type,
      port,
      replication_group_id,
      snapshot_arns,
      snapshot_name,
      subnet_group_name,
    ]

    postcondition {
      condition     = self.replication_group_id == local.cluster_name
      error_message = "The cache is ${self.replication_group_id} in AWS, but the inputs give ${local.cluster_name}. Another name needs a new, empty cache. Set cluster_name = \"${self.replication_group_id}\" to keep this one."
    }

    postcondition {
      condition     = coalesce(self.kms_key_id, "none") == coalesce(var.kms_key_arn, "none")
      error_message = "The cache uses the key ${coalesce(self.kms_key_id, "of AWS")}, but the inputs give ${coalesce(var.kms_key_arn, "the key of AWS")}. AWS cannot change it. Set it as it was, or make a second cache with another name from a backup."
    }

    postcondition {
      condition     = self.network_type == var.network_type && self.port == local.port
      error_message = "The cache has network_type ${self.network_type} and port ${self.port}, and AWS cannot change them. Set them as they were, or make a second cache with another name from a backup."
    }

    postcondition {
      condition     = local.joined ? true : self.data_tiering_enabled == local.data_tiering
      error_message = "The cache was made ${self.data_tiering_enabled ? "with" : "without"} a gd type, and AWS cannot change that. Got node_type ${coalesce(var.node_type, "null")}."
    }

    postcondition {
      condition     = coalesce(var.durability, "disabled") == (contains(["sync", "async"], coalesce(self.durability, "disabled")) ? self.durability : "disabled")
      error_message = "durability is ${coalesce(self.durability, "disabled")} in AWS, but the input is ${coalesce(var.durability, "null")}. The provider would make a new, empty cache. Run aws elasticache modify-replication-group --replication-group-id ${local.cluster_name} --durability ${coalesce(var.durability, "disabled")}, wait until it is available, and plan again."
    }

    precondition {
      condition     = alltrue([for user in values(local.password_users) : split(":", user.secret_arn)[3] == data.aws_region.current.region])
      error_message = "users[*].password.secret_arn must be a secret of the Region ${data.aws_region.current.region}, like the cache."
    }

    precondition {
      condition     = var.notification_topic_arn == null ? true : split(":", var.notification_topic_arn)[3] == data.aws_region.current.region && split(":", var.notification_topic_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "notification_topic_arn must be a topic of the Region ${data.aws_region.current.region} and the account ${data.aws_caller_identity.current.account_id}, like the cache. Got ${coalesce(var.notification_topic_arn, "null")}."
    }
  }

  depends_on = [data.aws_kms_key.this, module.log_group]
}

resource "aws_elasticache_cluster" "this" {
  count = !local.serverless && local.memcached ? 1 : 0

  cluster_id                 = local.cluster_name
  engine                     = "memcached"
  engine_version             = var.engine_version
  node_type                  = var.node_type
  num_cache_nodes            = local.memcached_settings.nodes
  az_mode                    = local.memcached_settings.nodes > 1 ? "cross-az" : "single-az"
  port                       = local.port
  parameter_group_name       = one(aws_elasticache_parameter_group.this[*].name)
  subnet_group_name          = aws_elasticache_subnet_group.this[0].name
  security_group_ids         = var.security_group_ids
  network_type               = var.network_type
  ip_discovery               = local.ip_discovery
  transit_encryption_enabled = local.memcached_settings.tls
  maintenance_window         = var.maintenance_window
  apply_immediately          = var.apply_immediately
  notification_topic_arn     = var.notification_topic_arn
  tags                       = local.tags

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [cluster_id, network_type, node_type, port, subnet_group_name, transit_encryption_enabled]

    postcondition {
      condition     = self.cluster_id == local.cluster_name && self.network_type == var.network_type && self.port == local.port && self.transit_encryption_enabled == local.memcached_settings.tls
      error_message = "The cache is ${self.cluster_id} with network_type ${self.network_type}, port ${self.port} and TLS ${self.transit_encryption_enabled}. AWS cannot change them. Set the inputs as they were, or make a second cache with another name."
    }

    postcondition {
      condition     = self.node_type == var.node_type
      error_message = "The cache has ${self.node_type} nodes, but node_type is ${coalesce(var.node_type, "null")}. The provider would make a new cache. Run aws elasticache modify-cache-cluster --cache-cluster-id ${local.cluster_name} --cache-node-type ${coalesce(var.node_type, "null")} --apply-immediately, wait until it is available, and plan again."
    }

    precondition {
      condition     = var.notification_topic_arn == null ? true : split(":", var.notification_topic_arn)[3] == data.aws_region.current.region && split(":", var.notification_topic_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "notification_topic_arn must be a topic of the Region ${data.aws_region.current.region} and the account ${data.aws_caller_identity.current.account_id}, like the cache. Got ${coalesce(var.notification_topic_arn, "null")}."
    }
  }
}
