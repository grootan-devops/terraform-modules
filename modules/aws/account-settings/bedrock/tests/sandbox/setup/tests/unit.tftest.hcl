mock_provider "aws" {
  mock_resource "aws_bedrock_guardrail" {
    defaults = { guardrail_arn = "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5" }
  }

  mock_resource "aws_bedrock_guardrail_version" {
    defaults = { version = "1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }
}

run "guardrail" {
  command = apply

  assert {
    condition     = output.guardrail_arn == "arn:aws:bedrock:us-east-1:111122223333:guardrail/a1b2c3d4e5" && output.guardrail_version == "1"
    error_message = "The helper must give a guardrail and its published version."
  }

  assert {
    condition     = output.account_id == "111122223333" && output.region == "us-east-1"
    error_message = "The helper must give the account and Region."
  }
}
