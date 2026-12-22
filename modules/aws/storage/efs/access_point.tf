resource "aws_efs_access_point" "this" {
  for_each = var.access_points

  file_system_id = aws_efs_file_system.this.id

  posix_user {
    uid            = each.value.posix_user.uid
    gid            = each.value.posix_user.gid
    secondary_gids = length(each.value.posix_user.secondary_gids) > 0 ? each.value.posix_user.secondary_gids : null
  }

  dynamic "root_directory" {
    for_each = each.value.root_directory == null ? [] : [each.value.root_directory]

    content {
      path = root_directory.value.path

      creation_info {
        owner_uid   = root_directory.value.creation_info.owner_uid
        owner_gid   = root_directory.value.creation_info.owner_gid
        permissions = root_directory.value.creation_info.permissions
      }
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
