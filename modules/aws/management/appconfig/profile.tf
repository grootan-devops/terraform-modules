resource "aws_appconfig_configuration_profile" "this" {
  for_each = var.profiles

  application_id     = aws_appconfig_application.this.id
  name               = each.key
  description        = each.value.description
  type               = each.value.type
  location_uri       = each.value.hosted != null ? "hosted" : "ssm-parameter://${trimprefix(each.value.ssm_parameter_name, "/")}"
  retrieval_role_arn = each.value.retrieval_role_arn
  kms_key_identifier = data.aws_kms_key.this.arn
  tags               = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "validator" {
    for_each = each.value.validators

    content {
      type    = validator.value.type
      content = validator.value.content
    }
  }
}

resource "aws_appconfig_hosted_configuration_version" "this" {
  for_each = local.hosted_profiles

  application_id           = aws_appconfig_application.this.id
  configuration_profile_id = aws_appconfig_configuration_profile.this[each.key].configuration_profile_id
  content                  = each.value.hosted.content
  content_type             = each.value.hosted.content_type
  description              = "Version managed by Terraform for ${each.key}"
  version_label            = each.value.hosted.version_label
}
