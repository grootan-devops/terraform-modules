module "role" {
  source = "../../security/iam/role"

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-delivery"
  tags                     = var.tags
  description              = "Firehose delivery role for stream ${local.stream_name}. Used by this stream only."
  trusted_services         = ["firehose.amazonaws.com"]
  inline_policies          = { delivery = { json = local.delivery_policy_json } }
  permissions_boundary_arn = var.permissions_boundary_arn
}
