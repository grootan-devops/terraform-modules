override_resource {
  target = aws_cloudcontrolapi_resource.harness
  values = { id = "arn:aws:bedrock-agentcore:us-east-1:111122223333:harness/agent-a1b2c3d4e5", properties = "{}" }
}

mock_provider "time" {}
