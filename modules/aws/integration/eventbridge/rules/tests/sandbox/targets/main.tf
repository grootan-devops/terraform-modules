terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

resource "aws_cloudformation_stack" "targets" {
  name         = "ebr-sbx-targets"
  capabilities = ["CAPABILITY_IAM"]

  template_body = jsonencode({
    Resources = {
      Role = {
        Type = "AWS::IAM::Role"
        Properties = {
          AssumeRolePolicyDocument = {
            Version   = "2012-10-17"
            Statement = [{ Effect = "Allow", Principal = { Service = ["lambda.amazonaws.com", "states.amazonaws.com"] }, Action = "sts:AssumeRole" }]
          }
        }
      }
      Function = {
        Type = "AWS::Lambda::Function"
        Properties = {
          Runtime = "python3.13"
          Handler = "index.handler"
          Role    = { "Fn::GetAtt" = ["Role", "Arn"] }
          Code    = { ZipFile = "def handler(event, context):\n    return None\n" }
        }
      }
      StateMachine = {
        Type = "AWS::StepFunctions::StateMachine"
        Properties = {
          RoleArn          = { "Fn::GetAtt" = ["Role", "Arn"] }
          DefinitionString = jsonencode({ StartAt = "Done", States = { Done = { Type = "Succeed" } } })
        }
      }
      HealthCheck = {
        Type = "AWS::Route53::HealthCheck"
        Properties = {
          HealthCheckConfig = { Type = "CALCULATED", HealthThreshold = 0, ChildHealthChecks = [] }
        }
      }
    }
    Outputs = {
      FunctionArn     = { Value = { "Fn::GetAtt" = ["Function", "Arn"] } }
      StateMachineArn = { Value = { Ref = "StateMachine" } }
      HealthCheckId   = { Value = { Ref = "HealthCheck" } }
    }
  })
}

data "aws_partition" "current" {}

output "function_arn" {
  description = "ARN of a function that does nothing."
  value       = aws_cloudformation_stack.targets.outputs["FunctionArn"]
}

output "state_machine_arn" {
  description = "ARN of a state machine that ends at once."
  value       = aws_cloudformation_stack.targets.outputs["StateMachineArn"]
}

output "health_check_arn" {
  description = "ARN of a health check that is always healthy."
  value       = "arn:${data.aws_partition.current.partition}:route53:::healthcheck/${aws_cloudformation_stack.targets.outputs["HealthCheckId"]}"
}
