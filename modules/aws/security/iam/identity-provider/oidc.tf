resource "aws_iam_openid_connect_provider" "this" {
  for_each = local.oidc_set

  url             = var.oidc.url
  client_id_list  = var.oidc.client_ids
  thumbprint_list = length(var.oidc.thumbprints) > 0 ? var.oidc.thumbprints : null
  tags            = local.tags
}
