resource "aws_cloudwatch_event_rule" "alert" {
  for_each = var.alerts

  name           = "${local.rendered_name}-security-hub-${each.key}"
  description    = "Security Hub findings to ${each.value.sns_topic_arn}."
  event_bus_name = "default"
  state          = each.value.enabled ? "ENABLED" : "DISABLED"
  tags           = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-security-hub-${each.key}" })

  event_pattern = jsonencode({
    source        = ["aws.securityhub"]
    "detail-type" = ["Findings Imported V2"]
    detail = {
      findings = merge(
        { severity = sort(each.value.severities), status = ["New"] },
        length(each.value.account_ids) > 0 ? { cloud = { account = { uid = sort(each.value.account_ids) } } } : {},
        length(each.value.products) > 0 ? { metadata = { product = { name = sort(each.value.products) } } } : {},
      )
    }
  })
}

resource "aws_cloudwatch_event_target" "alert" {
  for_each = var.alerts

  rule           = aws_cloudwatch_event_rule.alert[each.key].name
  event_bus_name = "default"
  target_id      = "sns"
  arn            = each.value.sns_topic_arn

  input_transformer {
    input_paths = {
      severity = "$.detail.findings[0].severity"
      title    = "$.detail.findings[0].finding_info.title"
      product  = "$.detail.findings[0].metadata.product.name"
      account  = "$.detail.findings[0].cloud.account.uid"
      region   = "$.detail.findings[0].cloud.region"
      id       = "$.detail.findings[0].finding_info.uid"
    }

    input_template = "\"<severity> finding of <product> in account <account>, <region>: <title>. ID: <id>\""
  }
}
