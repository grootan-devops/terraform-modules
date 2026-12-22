resource "aws_iam_openid_connect_provider" "this" {
  for_each = var.oidc_providers

  url             = each.value.url
  client_id_list  = sort(each.value.client_ids)
  thumbprint_list = length(each.value.thumbprints) > 0 ? each.value.thumbprints : null
  tags            = local.tags[each.key]
}
