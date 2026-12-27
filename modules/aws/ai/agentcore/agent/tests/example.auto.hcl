override_resource {
  target = module.portal_agent.aws_bedrockagentcore_harness.this
  values = { arn = "arn:aws:bedrock-agentcore:eu-central-1:111122223333:harness/shop_portal-a1b2c3d4e5", harness_id = "shop_portal-a1b2c3d4e5", max_tokens = null }
}
