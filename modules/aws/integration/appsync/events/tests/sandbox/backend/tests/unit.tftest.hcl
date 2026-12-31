mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_resource "aws_cloudformation_stack" {
    defaults = {
      outputs = {
        TableArn    = "arn:aws:dynamodb:us-east-1:111122223333:table/sbx"
        FunctionArn = "arn:aws:lambda:us-east-1:111122223333:function:sbx"
      }
    }
  }
}

run "backend" {
  command = apply

  assert {
    condition     = output.table_arn == "arn:aws:dynamodb:us-east-1:111122223333:table/sbx" && output.function_arn == "arn:aws:lambda:us-east-1:111122223333:function:sbx"
    error_message = "The helper returns the table and the function."
  }
}
