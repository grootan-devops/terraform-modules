resource "aws_cloudcontrolapi_resource" "hub" {
  count = var.enabled ? 1 : 0

  type_name = "AWS::SecurityHub::HubV2"

  desired_state = jsonencode({
    SecurityHubPlan = var.plan == "essentials" ? "SECURITYHUB_ESSENTIALS" : "SECURITYHUB"
    Tags            = merge(var.tags, local.governance_tags)
  })
}

resource "aws_securityhub_feature_v2" "network_scanning" {
  count = var.network_scanning != null ? 1 : 0

  feature_name   = "NETWORK_SCANNING"
  feature_status = var.network_scanning ? "ENABLED" : "DISABLED"

  depends_on = [aws_cloudcontrolapi_resource.hub]
}

resource "aws_securityhub_aggregator_v2" "this" {
  count = var.aggregation != null ? 1 : 0

  region_linking_mode = var.aggregation.mode
  linked_regions      = length(var.aggregation.regions) > 0 ? var.aggregation.regions : null
  tags                = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-aggregator" })

  depends_on = [aws_cloudcontrolapi_resource.hub]
}
