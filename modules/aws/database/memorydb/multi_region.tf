resource "aws_memorydb_multi_region_cluster" "this" {
  count = local.kind == "first" ? 1 : 0

  multi_region_cluster_name_suffix = local.cluster_name
  description                      = local.description
  engine                           = var.engine
  engine_version                   = var.engine_version
  node_type                        = var.node_type
  num_shards                       = var.shards
  tls_enabled                      = true
  tags                             = merge(local.tags, { Name = local.cluster_name })

  lifecycle {
    create_before_destroy = true

    ignore_changes = [multi_region_cluster_name_suffix, node_type, tls_enabled]

    postcondition {
      condition     = self.multi_region_cluster_name_suffix == local.cluster_name
      error_message = "The multi-Region cluster has the name part ${self.multi_region_cluster_name_suffix} in AWS, but the inputs give ${local.cluster_name}. Another name needs new clusters in all Regions. Set cluster_name = \"${self.multi_region_cluster_name_suffix}\"."
    }

    postcondition {
      condition     = self.node_type == var.node_type
      error_message = "The multi-Region cluster has ${self.node_type} nodes, but node_type is ${var.node_type}. The provider would delete the clusters in all Regions to change this. AWS can do it without that: run aws memorydb update-multi-region-cluster --multi-region-cluster-name ${coalesce(self.multi_region_cluster_name, "<name>")} --node-type ${var.node_type}, wait until it is done, and plan again."
    }
  }
}

resource "aws_memorydb_cluster" "member" {
  count = var.global == null ? 0 : 1

  name                       = local.cluster_name
  description                = local.description
  multi_region_cluster_name  = local.global_id
  auto_minor_version_upgrade = false
  node_type                  = var.node_type
  num_shards                 = var.shards
  num_replicas_per_shard     = var.replicas
  acl_name                   = local.acl_name
  tls_enabled                = true
  kms_key_arn                = var.kms_key_arn
  subnet_group_name          = aws_memorydb_subnet_group.this.name
  security_group_ids         = var.security_group_ids
  network_type               = var.network_type
  ip_discovery               = local.ip_discovery
  snapshot_retention_limit   = var.backup_retention_days
  snapshot_window            = var.backup_window
  final_snapshot_name        = local.final_snapshot_name
  snapshot_name              = try(var.restore.snapshot_name, null)
  snapshot_arns              = try(var.restore.s3_arns, null)
  maintenance_window         = var.maintenance_window
  sns_topic_arn              = var.notification_topic_arn
  tags                       = merge(local.tags, { Name = local.cluster_name })

  lifecycle {
    create_before_destroy = true

    ignore_changes = [
      auto_minor_version_upgrade,
      data_tiering,
      kms_key_arn,
      multi_region_cluster_name,
      name,
      network_type,
      node_type,
      num_shards,
      parameter_group_name,
      port,
      snapshot_arns,
      snapshot_name,
      subnet_group_name,
      tls_enabled,
    ]

    precondition {
      condition     = var.notification_topic_arn == null ? true : join(":", slice(split(":", var.notification_topic_arn), 3, 5)) == "${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}"
      error_message = "notification_topic_arn must be a topic of this account and Region, ${data.aws_caller_identity.current.account_id} and ${data.aws_region.current.region}. Got ${coalesce(var.notification_topic_arn, "null")}."
    }

    postcondition {
      condition     = self.name == local.cluster_name
      error_message = "The cluster is ${self.name} in AWS, but the inputs give ${local.cluster_name}. Another name needs a new cluster. Set cluster_name = \"${self.name}\" to keep this one."
    }

    postcondition {
      condition     = self.multi_region_cluster_name == local.global_id
      error_message = "The cluster belongs to the multi-Region cluster ${coalesce(self.multi_region_cluster_name, "none")}, but global gives ${local.global_id}. AWS cannot move it. Set global as it was."
    }

    postcondition {
      condition     = coalesce(self.kms_key_arn, "none") == coalesce(var.kms_key_arn, "none")
      error_message = "The cluster uses the key ${coalesce(self.kms_key_arn, "of AWS")}, but the inputs give ${coalesce(var.kms_key_arn, "the key of AWS")}. AWS cannot change the key of a cluster. Set encryption and kms_key_arn as they were."
    }

    postcondition {
      condition     = self.network_type == var.network_type
      error_message = "The cluster has the network type ${self.network_type}, and AWS cannot change it. Got network_type \"${var.network_type}\". Set it as it was."
    }

    postcondition {
      condition     = self.node_type == var.node_type
      error_message = "The cluster has ${self.node_type} nodes, but node_type is ${var.node_type}. The size belongs to the multi-Region cluster: change it with aws memorydb update-multi-region-cluster --multi-region-cluster-name ${local.global_id} --node-type ${var.node_type}, wait until it is done, and plan again."
    }
  }

  depends_on = [data.aws_kms_key.this]
}

check "joined_shards" {
  assert {
    condition     = alltrue([for cluster in aws_memorydb_cluster.member : local.kind == "first" || cluster.num_shards == var.shards])
    error_message = "This cluster has ${try(aws_memorydb_cluster.member[0].num_shards, 0)} shards, but shards is ${var.shards}. The call with global.create changes them for all Regions, not this call. If that call changes them in the same run, this message is gone with the next plan."
  }
}
