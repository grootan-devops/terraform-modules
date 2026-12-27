resource "aws_guardduty_filter" "this" {
  for_each = var.filters

  detector_id = local.detector_id
  name        = "${local.rendered_name}-${each.key}"
  description = each.value.description
  action      = each.value.archive ? "ARCHIVE" : "NOOP"
  rank        = each.value.position == null ? index(keys(var.filters), each.key) + 1 : each.value.position
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  finding_criteria {
    dynamic "criterion" {
      for_each = each.value.criteria

      content {
        field                 = criterion.key
        equals                = criterion.value.equals
        not_equals            = criterion.value.not_equals
        matches               = criterion.value.matches
        not_matches           = criterion.value.not_matches
        greater_than          = criterion.value.greater_than
        greater_than_or_equal = criterion.value.greater_than_or_equal
        less_than             = criterion.value.less_than
        less_than_or_equal    = criterion.value.less_than_or_equal
      }
    }
  }
}

resource "aws_guardduty_ipset" "this" {
  for_each = var.trusted_ip_lists

  detector_id = local.detector_id
  name        = "${local.rendered_name}-${each.key}"
  location    = each.value.location
  format      = each.value.format
  activate    = each.value.enabled
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_guardduty_threatintelset" "this" {
  for_each = var.threat_ip_lists

  detector_id = local.detector_id
  name        = "${local.rendered_name}-${each.key}"
  location    = each.value.location
  format      = each.value.format
  activate    = each.value.enabled
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
