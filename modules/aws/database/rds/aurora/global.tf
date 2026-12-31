resource "aws_rds_global_cluster" "this" {
  count = try(var.global.create, false) ? 1 : 0

  global_cluster_identifier    = local.global_name
  source_db_cluster_identifier = local.cluster_is_there ? "arn:${data.aws_partition.current.partition}:rds:${local.region}:${data.aws_caller_identity.current.account_id}:cluster:${local.cluster_name}" : null
  engine                       = var.engine
  engine_version               = var.engine_version
  engine_lifecycle_support     = local.is_mysql ? null : "open-source-rds-extended-support-disabled"
  storage_encrypted            = local.cluster_is_there ? null : true
  deletion_protection          = var.deletion_protection
  force_destroy                = !var.deletion_protection
  tags                         = merge(local.tags, { Name = local.global_name })

  lifecycle {
    ignore_changes = [engine, engine_lifecycle_support, global_cluster_identifier, source_db_cluster_identifier, storage_encrypted]

    postcondition {
      condition     = startswith(self.engine_version_actual, "${local.major_version}.") || var.updates.allow_major
      error_message = "The global database runs ${self.engine_version_actual}, and engine_version is ${var.engine_version}: another major version. If AWS already has the newer one, set engine_version to it. To upgrade, read \"Upgrades\" in the README and set updates.allow_major = true. There is no way back."
    }

    postcondition {
      condition = sort([
        join(".", [for number in regexall("[0-9]+", self.engine_version_actual) : format("%05d", number)]),
        join(".", [for number in regexall("[0-9]+", var.engine_version) : format("%05d", number)]),
      ])[0] == join(".", [for number in regexall("[0-9]+", self.engine_version_actual) : format("%05d", number)])
      error_message = "The global database already runs ${self.engine_version_actual}, newer than engine_version ${var.engine_version}. Set engine_version to ${self.engine_version_actual} in the calls of all Regions."
    }
  }
}
