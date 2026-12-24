resource "terraform_data" "content" {
  for_each = local.hosted_by_terraform

  input = sha256(each.value.hosted.content)
}

resource "aws_appconfig_hosted_configuration_version" "this" {
  for_each = local.hosted_by_terraform

  application_id           = aws_appconfig_application.this.id
  configuration_profile_id = aws_appconfig_configuration_profile.this[each.key].configuration_profile_id
  content                  = each.value.hosted.content
  content_type             = each.value.hosted.content_type
  version_label            = each.value.hosted.version_label

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [content]
    replace_triggered_by  = [terraform_data.content[each.key]]
  }

  depends_on = [aws_appconfig_extension_association.this]
}

resource "aws_appconfig_hosted_configuration_version" "first" {
  for_each = local.hosted_by_hand

  application_id           = aws_appconfig_application.this.id
  configuration_profile_id = aws_appconfig_configuration_profile.this[each.key].configuration_profile_id
  content                  = each.value.hosted.content
  content_type             = each.value.hosted.content_type
  version_label            = each.value.hosted.version_label

  lifecycle {
    ignore_changes = [content, content_type, version_label]
  }

  depends_on = [aws_appconfig_extension_association.this]
}
