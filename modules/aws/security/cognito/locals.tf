locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  default_read_attributes = [
    "address", "birthdate", "email", "email_verified", "family_name", "gender",
    "given_name", "locale", "middle_name", "name", "nickname", "phone_number",
    "phone_number_verified", "picture", "preferred_username", "profile",
    "updated_at", "website", "zoneinfo",
  ]

  default_write_attributes = [
    "address", "birthdate", "email", "family_name", "gender", "given_name",
    "locale", "middle_name", "name", "nickname", "phone_number",
    "picture", "preferred_username", "profile", "updated_at", "website", "zoneinfo",
  ]

  custom_attribute_names = [for attribute in var.custom_schema_attributes : "custom:${attribute.name}"]

  # Custom attributes are readable and writable by every client unless a client overrides the list.
  read_attributes  = concat(coalesce(var.user_pool.read_attributes, local.default_read_attributes), local.custom_attribute_names)
  write_attributes = concat(coalesce(var.user_pool.write_attributes, local.default_write_attributes), local.custom_attribute_names)

  lambda_arns = [
    var.lambda_triggers.create_auth_challenge,
    var.lambda_triggers.custom_message,
    var.lambda_triggers.define_auth_challenge,
    var.lambda_triggers.post_authentication,
    var.lambda_triggers.post_confirmation,
    var.lambda_triggers.pre_authentication,
    var.lambda_triggers.pre_sign_up,
    var.lambda_triggers.pre_token_generation,
    var.lambda_triggers.user_migration,
    var.lambda_triggers.verify_auth_challenge_response,
    try(var.lambda_triggers.custom_email_sender.lambda_arn, null),
  ]

  lambda_config_enabled = anytrue([for arn in local.lambda_arns : arn != null])

  logging_enabled = var.cloudwatch_logs.enabled
  log_group_name  = "/aws/cognito/${local.rendered_name}"
}
