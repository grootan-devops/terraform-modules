resource "aws_efs_file_system" "this" {
  availability_zone_name          = var.one_zone
  encrypted                       = true
  kms_key_id                      = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
  performance_mode                = "generalPurpose"
  throughput_mode                 = var.throughput.mode
  provisioned_throughput_in_mibps = var.throughput.mib_per_second
  tags                            = local.tags

  dynamic "lifecycle_policy" {
    for_each = local.move_policies

    content {
      transition_to_ia                    = lifecycle_policy.key == "transition_to_ia" ? lifecycle_policy.value : null
      transition_to_archive               = lifecycle_policy.key == "transition_to_archive" ? lifecycle_policy.value : null
      transition_to_primary_storage_class = lifecycle_policy.key == "transition_to_primary_storage_class" ? lifecycle_policy.value : null
    }
  }

  protection {
    replication_overwrite = var.allow_becoming_replica ? "DISABLED" : "ENABLED"
  }
}

resource "aws_efs_file_system_policy" "this" {
  file_system_id = aws_efs_file_system.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid       = "OnlyEncryptedConnections"
        Effect    = "Deny"
        Principal = { AWS = ["*"] }
        Action    = ["*"]
        Resource  = aws_efs_file_system.this.arn
        Condition = { Bool = { "aws:SecureTransport" = ["false"] } }
      }],
      local.everybody_statements,
      local.client_statements,
    )
  })
}

resource "aws_efs_mount_target" "this" {
  for_each = var.subnets

  file_system_id  = aws_efs_file_system.this.id
  subnet_id       = each.value
  security_groups = var.security_group_ids
  ip_address_type = { ipv4 = "IPV4_ONLY", ipv6 = "IPV6_ONLY", dualstack = "DUAL_STACK" }[var.ip_type]
  ip_address      = try(var.fixed_ips[each.key].ipv4, null)
  ipv6_address    = try(var.fixed_ips[each.key].ipv6, null)
}

resource "aws_efs_access_point" "this" {
  for_each = var.access_points

  file_system_id = aws_efs_file_system.this.id
  tags           = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  posix_user {
    uid            = each.value.uid
    gid            = each.value.gid
    secondary_gids = length(each.value.secondary_gids) > 0 ? each.value.secondary_gids : null
  }

  root_directory {
    path = each.value.path == null ? "/${each.key}" : each.value.path

    dynamic "creation_info" {
      for_each = each.value.path == "/" ? [] : [each.value]

      content {
        owner_uid   = creation_info.value.uid
        owner_gid   = creation_info.value.gid
        permissions = creation_info.value.permissions
      }
    }
  }
}

resource "aws_efs_backup_policy" "this" {
  file_system_id = aws_efs_file_system.this.id

  backup_policy {
    status = var.automatic_backup ? "ENABLED" : "DISABLED"
  }
}

resource "aws_efs_replication_configuration" "this" {
  count = var.replica == null ? 0 : 1

  source_file_system_id = aws_efs_file_system.this.id

  destination {
    region                 = var.replica.region
    kms_key_id             = var.replica.kms_key_arn
    availability_zone_name = var.replica.one_zone
    file_system_id         = var.replica.file_system_id
  }
}
