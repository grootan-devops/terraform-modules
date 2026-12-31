mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_resource "aws_cloudformation_stack" {
    defaults = { outputs = { Arn = "arn:aws:lambda:us-east-1:111122223333:function:http-sbx" } }
  }
}

run "function" {
  command = apply

  assert {
    condition     = output.arn == "arn:aws:lambda:us-east-1:111122223333:function:http-sbx" && can(jsondecode(aws_cloudformation_stack.function.template_body))
    error_message = "The helper returns the function."
  }
}
