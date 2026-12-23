resource "aws_resiliencehubv2_service" "this" {
  for_each = var.services

  name                 = "${local.rendered_name}-${each.key}"
  description          = each.value.description
  regions              = each.value.regions
  policy_arn           = each.value.policy == null ? null : lookup(local.policy_arns, each.value.policy, each.value.policy)
  dependency_discovery = each.value.dependency_discovery ? "ENABLED" : "DISABLED"
  kms_key_id           = local.kms_key_arn
  tags                 = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  permission_model {
    invoker_role_name = coalesce(each.value.role_name, try(module.role[each.key].name, null))

    dynamic "cross_account_role" {
      for_each = each.value.other_account_roles

      content {
        cross_account_role_arn = cross_account_role.value.role_arn
        external_id            = cross_account_role.value.external_id
      }
    }
  }

  dynamic "associated_system" {
    for_each = each.value.systems

    content {
      system_arn       = aws_resiliencehubv2_system.this[associated_system.key].arn
      user_journey_ids = length(associated_system.value) > 0 ? [for journey in associated_system.value : aws_resiliencehubv2_user_journey.this["${associated_system.key}/${journey}"].user_journey_id] : null
    }
  }
}

resource "aws_resiliencehubv2_service_function" "this" {
  for_each = local.functions

  service_arn = aws_resiliencehubv2_service.this[each.value.service].arn
  name        = each.value.name
  description = each.value.description
  criticality = each.value.primary ? "PRIMARY" : "SUPPLEMENTAL"
}

resource "aws_resiliencehubv2_assertion" "this" {
  for_each = local.assertions

  service_arn = aws_resiliencehubv2_service.this[each.value.service].arn
  text        = each.value.text
}

resource "aws_resiliencehubv2_input_source" "this" {
  for_each = local.sources

  service_arn = aws_resiliencehubv2_service.this[each.value.service].arn

  resource_configuration {
    cfn_stack_arn      = each.value.cloudformation_stack_arn
    design_file_s3_url = each.value.design_file_url
    tf_state_file_url  = each.value.terraform_state_url

    dynamic "eks" {
      for_each = each.value.eks == null ? [] : [each.value.eks]

      content {
        cluster_arn = eks.value.cluster_arn
        namespaces  = eks.value.namespaces

        dynamic "label_selector" {
          for_each = length(eks.value.match_labels) + length(eks.value.match_expressions) > 0 ? [eks.value] : []

          content {
            match_labels = length(label_selector.value.match_labels) > 0 ? label_selector.value.match_labels : null

            dynamic "match_expressions" {
              for_each = label_selector.value.match_expressions

              content {
                key      = match_expressions.value.key
                operator = match_expressions.value.operator
                values   = length(match_expressions.value.values) > 0 ? match_expressions.value.values : null
              }
            }
          }
        }
      }
    }

    dynamic "resource_tag" {
      for_each = each.value.tags

      content {
        key    = resource_tag.key
        values = resource_tag.value
      }
    }
  }
}
