mock_provider "aws" {}

run "helper" {
  command = apply

  variables {
    user_pool_id = "us-east-1_a1b2c3d4e"
  }

  assert {
    condition     = startswith(aws_cognito_user_pool_client.this.name, output.name_prefix) && output.id == aws_cognito_user_pool_client.this.id
    error_message = "The helper returns the client and the start of its name."
  }
}
