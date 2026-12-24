mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_resource "aws_cloudformation_stack" {
    defaults = {
      outputs = {
        FunctionArn     = "arn:aws:lambda:us-east-1:111122223333:function:ebr-sbx"
        StateMachineArn = "arn:aws:states:us-east-1:111122223333:stateMachine:ebr-sbx"
        HealthCheckId   = "11111111-1111-4111-8111-111111111111"
      }
    }
  }
}

run "targets" {
  command = apply

  assert {
    condition     = output.function_arn == "arn:aws:lambda:us-east-1:111122223333:function:ebr-sbx" && output.state_machine_arn == "arn:aws:states:us-east-1:111122223333:stateMachine:ebr-sbx" && output.health_check_arn == "arn:aws:route53:::healthcheck/11111111-1111-4111-8111-111111111111"
    error_message = "The helper returns the function, the state machine and the health check."
  }
}
