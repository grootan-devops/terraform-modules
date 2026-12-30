override_resource {
  target = module.support_agent.aws_cloudcontrolapi_resource.harness
  values = { id = "arn:aws:bedrock-agentcore:eu-central-1:111122223333:harness/shop_prod_support-a1b2c3d4e5", properties = "{}" }
}

override_resource {
  target = module.sales_agent.aws_cloudcontrolapi_resource.harness
  values = { id = "arn:aws:bedrock-agentcore:eu-central-1:111122223333:harness/shop_prod_sales-a1b2c3d4e5", properties = "{}" }
}

override_resource {
  target = module.portal_agent.aws_cloudcontrolapi_resource.harness
  values = { id = "arn:aws:bedrock-agentcore:eu-central-1:111122223333:harness/shop_portal-a1b2c3d4e5", properties = "{}" }
}

mock_provider "time" {}
