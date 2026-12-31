resource "aws_route53profiles_resource_association" "this" {
  for_each = local.resources

  name         = local.names[each.key]
  profile_id   = local.profile_id
  resource_arn = each.value

  lifecycle {
    precondition {
      condition     = contains(["", data.aws_region.current.region], split(":", each.value)[3])
      error_message = "${each.key} is in another Region than the profile, which is in ${data.aws_region.current.region}. Got ${each.value}."
    }
  }
}

resource "terraform_data" "firewall_priority" {
  for_each = var.firewall_rule_groups

  input = each.value.priority
}

resource "aws_route53profiles_resource_association" "firewall" {
  for_each = var.firewall_rule_groups

  name                = local.names["firewall/${each.key}"]
  profile_id          = local.profile_id
  resource_arn        = each.value.arn
  resource_properties = jsonencode({ priority = each.value.priority })

  lifecycle {
    replace_triggered_by = [terraform_data.firewall_priority[each.key]]

    precondition {
      condition     = split(":", each.value.arn)[3] == data.aws_region.current.region
      error_message = "firewall_rule_groups[\"${each.key}\"] is in another Region than the profile, which is in ${data.aws_region.current.region}. Got ${each.value.arn}."
    }
  }
}
