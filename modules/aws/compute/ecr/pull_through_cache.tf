resource "aws_ecr_pull_through_cache_rule" "this" {
  for_each = var.pull_through_cache

  ecr_repository_prefix      = each.key
  upstream_registry_url      = lookup(local.upstreams, each.value.upstream, each.value.upstream)
  credential_arn             = each.value.secret_arn
  custom_role_arn            = each.value.role_arn
  upstream_repository_prefix = each.value.upstream_prefix
}
