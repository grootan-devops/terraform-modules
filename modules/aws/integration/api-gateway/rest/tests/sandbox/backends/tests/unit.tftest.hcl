mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_cloudformation_stack" {
    defaults = {
      outputs = {
        FunctionArn = "arn:aws:lambda:us-east-1:111122223333:function:rest-sbx"
        PoolArn     = "arn:aws:cognito-idp:us-east-1:111122223333:userpool/us-east-1_AbC"
        Issuer      = "https://cognito-idp.us-east-1.amazonaws.com/us-east-1_AbC"
        QueueArn    = "arn:aws:sqs:us-east-1:111122223333:rest-sbx"
        BusArn      = "arn:aws:events:us-east-1:111122223333:event-bus/rest-sbx"
        KeyId       = "a1b2c3d4e5"
      }
    }
  }
}

run "backends" {
  command = apply

  assert {
    condition     = output.function_arn == "arn:aws:lambda:us-east-1:111122223333:function:rest-sbx" && output.user_pool_arn == "arn:aws:cognito-idp:us-east-1:111122223333:userpool/us-east-1_AbC" && output.issuer == "https://cognito-idp.us-east-1.amazonaws.com/us-east-1_AbC" && output.queue_arn == "arn:aws:sqs:us-east-1:111122223333:rest-sbx" && output.event_bus_arn == "arn:aws:events:us-east-1:111122223333:event-bus/rest-sbx" && output.api_key_id == "a1b2c3d4e5" && output.account_id == "111122223333" && output.region == "us-east-1"
    error_message = "The helper must return the ID or ARN of each backend."
  }
}
