resource "aws_vpclattice_listener" "this" {
  for_each = local.listeners

  service_identifier = aws_vpclattice_service.this[each.value.service].id
  name               = each.value.name
  protocol           = each.value.protocol
  port               = coalesce(each.value.port, each.value.protocol == "HTTP" ? 80 : 443)
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.value.service}-${each.value.name}" })

  default_action {
    dynamic "fixed_response" {
      for_each = length(each.value.forward) == 0 ? [coalesce(each.value.fixed_response, 404)] : []

      content {
        status_code = fixed_response.value
      }
    }

    dynamic "forward" {
      for_each = length(each.value.forward) > 0 ? [each.value.forward] : []

      content {
        dynamic "target_groups" {
          for_each = forward.value

          content {
            target_group_identifier = aws_vpclattice_target_group.this["${each.value.service}/${target_groups.key}"].id
            weight                  = target_groups.value
          }
        }
      }
    }
  }

  depends_on = [aws_vpclattice_auth_policy.service, aws_vpclattice_target_group_attachment.this]
}

resource "aws_vpclattice_listener_rule" "this" {
  for_each = local.rules

  service_identifier  = aws_vpclattice_service.this[each.value.service].id
  listener_identifier = aws_vpclattice_listener.this[each.value.listener].listener_id
  name                = each.value.name
  priority            = each.value.priority
  tags                = merge(local.tags, { Name = "${local.rendered_name}-${replace(each.key, "/", "-")}" })

  match {
    http_match {
      method = each.value.method

      dynamic "path_match" {
        for_each = each.value.path_prefix != null || each.value.path_exact != null ? [each.value] : []

        content {
          case_sensitive = path_match.value.path_case_sensitive

          match {
            exact  = path_match.value.path_exact
            prefix = path_match.value.path_prefix
          }
        }
      }

      dynamic "header_matches" {
        for_each = each.value.headers

        content {
          name           = header_matches.key
          case_sensitive = header_matches.value.case_sensitive

          match {
            exact    = header_matches.value.exact
            prefix   = header_matches.value.prefix
            contains = header_matches.value.contains
          }
        }
      }
    }
  }

  action {
    dynamic "fixed_response" {
      for_each = each.value.fixed_response == null ? [] : [each.value.fixed_response]

      content {
        status_code = fixed_response.value
      }
    }

    dynamic "forward" {
      for_each = length(each.value.forward) > 0 ? [each.value.forward] : []

      content {
        dynamic "target_groups" {
          for_each = forward.value

          content {
            target_group_identifier = aws_vpclattice_target_group.this["${each.value.service}/${target_groups.key}"].id
            weight                  = target_groups.value
          }
        }
      }
    }
  }
}
