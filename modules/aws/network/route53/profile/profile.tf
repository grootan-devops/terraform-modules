resource "aws_route53profiles_profile" "this" {
  count = var.existing_profile == null ? 1 : 0

  name = local.rendered_name
  tags = local.tags
}

resource "aws_route53profiles_association" "this" {
  for_each = var.vpcs

  name        = local.names["vpc/${each.key}"]
  profile_id  = local.profile_id
  resource_id = each.value
  tags        = merge(local.tags, { Name = local.names["vpc/${each.key}"] })

  depends_on = [aws_route53profiles_resource_association.this, aws_route53profiles_resource_association.firewall]
}
