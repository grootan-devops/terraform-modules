resource "aws_resiliencehub_resiliency_policy" "this" {
  for_each = var.policies

  name                     = local.policy_names[each.key]
  tier                     = each.value.tier
  description              = each.value.description
  data_location_constraint = each.value.data_location_constraint
  tags                     = local.policy_tags[each.key]

  lifecycle {
    precondition {
      condition     = length(local.policy_names[each.key]) <= 60
      error_message = "The policy name ${local.policy_names[each.key]} has ${length(local.policy_names[each.key])} characters. Allowed: at most 60. Shorten application, environment or the policy key."
    }
  }

  policy {
    az {
      rpo = each.value.az.rpo
      rto = each.value.az.rto
    }

    hardware {
      rpo = each.value.hardware.rpo
      rto = each.value.hardware.rto
    }

    software {
      rpo = each.value.software.rpo
      rto = each.value.software.rto
    }

    dynamic "region" {
      for_each = each.value.region == null ? [] : [each.value.region]

      content {
        rpo = region.value.rpo
        rto = region.value.rto
      }
    }
  }
}
