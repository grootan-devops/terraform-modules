resource "aws_s3files_access_point" "this" {
  for_each = var.access_points

  file_system_id = aws_s3files_file_system.this.id

  posix_user {
    uid            = each.value.posix_user.uid
    gid            = each.value.posix_user.gid
    secondary_gids = each.value.posix_user.secondary_gids
  }

  dynamic "root_directory" {
    for_each = each.value.root_directory == null ? [] : [each.value.root_directory]

    content {
      path = root_directory.value.path

      dynamic "creation_permissions" {
        for_each = root_directory.value.creation_permissions == null ? [] : [root_directory.value.creation_permissions]

        content {
          owner_uid   = creation_permissions.value.owner_uid
          owner_gid   = creation_permissions.value.owner_gid
          permissions = creation_permissions.value.permissions
        }
      }
    }
  }

  tags = merge(local.tags, {
    Name = "${local.rendered_name}-${each.key}"
  })
}
