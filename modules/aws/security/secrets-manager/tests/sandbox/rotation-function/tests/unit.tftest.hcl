mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_resource "aws_cloudformation_stack" {
    defaults = { outputs = { Arn = "arn:aws:lambda:us-east-1:111122223333:function:sm-sbx" } }
  }
}

variables {
  secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:sm-sbx-dev-main-AbCdEf"
}

run "function" {
  command = apply

  assert {
    condition     = output.arn == "arn:aws:lambda:us-east-1:111122223333:function:sm-sbx" && aws_secretsmanager_secret_version.first.secret_string == null
    error_message = "The helper returns the function, and the state has no value."
  }
}
