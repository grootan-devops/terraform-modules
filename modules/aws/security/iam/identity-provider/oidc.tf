resource "aws_iam_openid_connect_provider" "this" {
  count = var.oidc != null ? 1 : 0

  url             = var.oidc.url
  client_id_list  = sort(var.oidc.client_ids)
  thumbprint_list = length(var.oidc.thumbprints) > 0 ? var.oidc.thumbprints : null
  tags            = local.tags
}
