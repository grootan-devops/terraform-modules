resource "terraform_data" "created" {
  input = {
    kind   = local.kind
    region = data.aws_region.current.region
    search = local.search
  }

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output.kind == local.kind
      error_message = "The cluster was made as \"${self.output.kind}\", and global now asks for \"${local.kind}\". AWS cannot change this for a cluster that exists: Terraform would delete it with its data. Set global as it was, or make a second cluster with another name and move the data with a snapshot. See Clusters in several Regions in the README. If the first apply failed before the cluster was made, run the next one with -replace='module.<name>.terraform_data.created'."
    }

    postcondition {
      condition     = self.output.region == data.aws_region.current.region
      error_message = "The cluster was made in ${self.output.region}, and the provider now works in ${data.aws_region.current.region}. Terraform would delete the cluster with its data. Use the provider of ${self.output.region} for this call, and make a second call for the other Region. If the first apply failed before the cluster was made, run the next one with -replace='module.<name>.terraform_data.created'."
    }

    postcondition {
      condition     = self.output.search == local.search
      error_message = "search-enabled in parameters works only for a new cluster, and this one was made ${self.output.search ? "with" : "without"} it. Set it as it was, or make a second cluster with another name from a snapshot of this one. If the first apply failed before the cluster was made, run the next one with -replace='module.<name>.terraform_data.created'."
    }
  }
}

resource "aws_memorydb_subnet_group" "this" {
  name        = local.cluster_name
  description = "Subnets of the MemoryDB cluster ${local.cluster_name}"
  subnet_ids  = var.subnet_ids
  tags        = merge(local.tags, { Name = local.cluster_name })
}

resource "aws_memorydb_cluster" "this" {
  count = var.global == null ? 1 : 0

  name                       = local.cluster_name
  description                = local.description
  engine                     = var.engine
  engine_version             = var.engine_version
  auto_minor_version_upgrade = false
  node_type                  = var.node_type
  data_tiering               = local.data_tiering
  num_shards                 = var.shards
  num_replicas_per_shard     = var.replicas
  parameter_group_name       = local.parameter_group_name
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
      error_message = "The cluster is ${self.name} in AWS, but the inputs give ${local.cluster_name}. Another name needs a new, empty cluster. Set cluster_name = \"${self.name}\" to keep this one."
    }

    postcondition {
      condition     = coalesce(self.kms_key_arn, "none") == coalesce(var.kms_key_arn, "none")
      error_message = "The cluster uses the key ${coalesce(self.kms_key_arn, "of AWS")}, but the inputs give ${coalesce(var.kms_key_arn, "the key of AWS")}. AWS cannot change the key of a cluster. Set encryption and kms_key_arn as they were, or make a second cluster with another name from a snapshot of this one."
    }

    postcondition {
      condition     = self.data_tiering == local.data_tiering
      error_message = "The cluster was made ${self.data_tiering ? "with" : "without"} data tiering, and AWS cannot change that. Got node_type \"${var.node_type}\". Stay ${self.data_tiering ? "with db.r6gd" : "without db.r6gd"}, or make a second cluster with another name."
    }

    postcondition {
      condition     = self.network_type == var.network_type
      error_message = "The cluster has the network type ${self.network_type}, and AWS cannot change it. Got network_type \"${var.network_type}\". Set it as it was, or make a second cluster with another name from a snapshot of this one."
    }

    postcondition {
      condition     = self.tls_enabled
      error_message = "This cluster has no TLS, and AWS cannot turn it on later. Make a second cluster with another name from a snapshot of this one."
    }
  }

  depends_on = [data.aws_kms_key.this]
}
