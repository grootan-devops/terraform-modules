resource "aws_sesv2_contact_list" "this" {
  count = var.contact_list == null ? 0 : 1

  contact_list_name = local.rendered_name
  description       = var.contact_list.description
  tags              = local.tags

  dynamic "topic" {
    for_each = var.contact_list.topics

    content {
      topic_name                  = topic.key
      display_name                = topic.value.display_name
      description                 = topic.value.description
      default_subscription_status = topic.value.subscribed_by_default ? "OPT_IN" : "OPT_OUT"
    }
  }
}

resource "aws_cloudcontrolapi_resource" "template" {
  for_each = var.templates

  type_name = "AWS::SES::Template"

  desired_state = jsonencode({
    Template = merge(
      {
        TemplateName = local.template_names[each.key]
        SubjectPart  = each.value.subject
      },
      each.value.html == null ? {} : { HtmlPart = each.value.html },
      each.value.text == null ? {} : { TextPart = each.value.text },
    )
    Tags = [for key, value in merge(local.tags, { Name = local.template_names[each.key] }) : { Key = key, Value = value }]
  })
}

resource "aws_sesv2_tenant" "this" {
  for_each = var.tenants

  tenant_name = "${local.rendered_name}-${each.key}"
  tags        = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_sesv2_tenant_resource_association" "this" {
  for_each = local.tenant_resources

  tenant_name  = aws_sesv2_tenant.this[each.value.tenant].tenant_name
  resource_arn = each.value.arn

  depends_on = [aws_cloudcontrolapi_resource.template]
}

resource "aws_sesv2_multi_region_endpoint" "this" {
  count = var.global_endpoint == null ? 0 : 1

  endpoint_name = local.rendered_name
  tags          = local.tags

  details {
    routes_details {
      region = var.global_endpoint.secondary_region
    }
  }

  lifecycle {
    precondition {
      condition     = var.global_endpoint.secondary_region != local.region
      error_message = "global_endpoint.secondary_region must be another Region than ${local.region}, the Region of this module."
    }
  }
}
