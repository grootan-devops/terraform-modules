resource "aws_cloudcontrolapi_resource" "resource_policy" {
  count = length(var.shared_with) + length(var.policy_statements) > 0 ? 1 : 0

  type_name = "AWS::EventsV2::ResourcePolicy"

  desired_state = jsonencode({
    EventBusArn    = local.bus_arn
    PolicyDocument = { Version = "2012-10-17", Statement = local.policy_statements }
  })

  lifecycle {
    replace_triggered_by = [terraform_data.bus]
  }
}
