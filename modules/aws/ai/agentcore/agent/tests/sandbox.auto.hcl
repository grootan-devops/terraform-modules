override_resource {
  target = aws_bedrockagentcore_harness.this
  values = { arn = "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/agent-a1b2c3d4e5", harness_id = "agent-a1b2c3d4e5", max_tokens = null }
}
