resource "aws_dax_subnet_group" "this" {
  name        = local.cluster_name
  description = "Subnets of the DAX cluster ${local.cluster_name}"
  subnet_ids  = var.subnet_ids
}

resource "aws_dax_parameter_group" "this" {
  name        = local.cluster_name
  description = "Cache times of the DAX cluster ${local.cluster_name}"

  parameters {
    name  = "query-ttl-millis"
    value = tostring(var.query_ttl_seconds * 1000)
  }

  parameters {
    name  = "record-ttl-millis"
    value = tostring(var.item_ttl_seconds * 1000)
  }
}

#trivy:ignore:AWS-0024
resource "aws_dax_cluster" "this" {
  cluster_name                     = local.cluster_name
  description                      = var.description
  node_type                        = var.node_type
  replication_factor               = var.node_count
  iam_role_arn                     = local.role_arn
  subnet_group_name                = aws_dax_subnet_group.this.name
  security_group_ids               = var.security_group_ids
  parameter_group_name             = aws_dax_parameter_group.this.name
  maintenance_window               = var.maintenance_window
  cluster_endpoint_encryption_type = "TLS"
  tags                             = local.tags

  server_side_encryption {
    enabled = true
  }

  lifecycle {
    precondition {
      condition     = alltrue([for table in values(var.tables) : startswith(table.arn, local.table_prefix)])
      error_message = "tables[*].arn must start with ${local.table_prefix}: a cluster works only with tables of its own account and Region. Got ${jsonencode({ for label, table in var.tables : label => table.arn })}."
    }

    precondition {
      condition     = alltrue([for table in values(var.tables) : table.kms_key_arn == null || try(split(":", table.kms_key_arn)[3] == data.aws_region.current.region, false)])
      error_message = "tables[*].kms_key_arn must be a key of the Region ${data.aws_region.current.region}, like the table. Got ${jsonencode({ for label, table in var.tables : label => table.kms_key_arn })}."
    }

    precondition {
      condition     = split(":", local.role_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "role.arn must be a role of this account, ${data.aws_caller_identity.current.account_id}. Got ${local.role_arn}."
    }
  }

  depends_on = [module.role]
}
