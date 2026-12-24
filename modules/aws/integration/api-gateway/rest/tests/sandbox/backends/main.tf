terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

resource "aws_cloudformation_stack" "this" {
  name         = "rest-sbx-backends"
  capabilities = ["CAPABILITY_IAM"]

  template_body = jsonencode({
    Resources = {
      Role = {
        Type = "AWS::IAM::Role"
        Properties = {
          AssumeRolePolicyDocument = {
            Version   = "2012-10-17"
            Statement = [{ Effect = "Allow", Principal = { Service = "lambda.amazonaws.com" }, Action = "sts:AssumeRole" }]
          }
          ManagedPolicyArns = ["arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"]
        }
      }
      Function = {
        Type = "AWS::Lambda::Function"
        Properties = {
          Runtime = "python3.13"
          Handler = "index.handler"
          Role    = { "Fn::GetAtt" = ["Role", "Arn"] }
          Code    = { ZipFile = "def handler(event, context):\n    return {'statusCode': 200, 'body': 'ok'}\n" }
        }
      }
      Pool  = { Type = "AWS::Cognito::UserPool", Properties = { UserPoolName = "rest-sbx" } }
      Queue = { Type = "AWS::SQS::Queue" }
      Bus   = { Type = "AWS::Events::EventBus", Properties = { Name = "rest-sbx" } }
      Key   = { Type = "AWS::ApiGateway::ApiKey", Properties = { Name = "rest-sbx", Enabled = true } }
    }
    Outputs = {
      FunctionArn = { Value = { "Fn::GetAtt" = ["Function", "Arn"] } }
      PoolArn     = { Value = { "Fn::GetAtt" = ["Pool", "Arn"] } }
      Issuer      = { Value = { "Fn::GetAtt" = ["Pool", "ProviderURL"] } }
      QueueArn    = { Value = { "Fn::GetAtt" = ["Queue", "Arn"] } }
      BusArn      = { Value = { "Fn::GetAtt" = ["Bus", "Arn"] } }
      KeyId       = { Value = { Ref = "Key" } }
    }
  })
}

output "account_id" {
  description = "Account of the test."
  value       = data.aws_caller_identity.current.account_id
}

output "region" {
  description = "Region of the test."
  value       = data.aws_region.current.region
}

output "function_arn" {
  description = "Function that answers ok."
  value       = aws_cloudformation_stack.this.outputs["FunctionArn"]
}

output "user_pool_arn" {
  description = "User pool without users."
  value       = aws_cloudformation_stack.this.outputs["PoolArn"]
}

output "issuer" {
  description = "Issuer of the tokens of the user pool."
  value       = aws_cloudformation_stack.this.outputs["Issuer"]
}

output "queue_arn" {
  description = "Queue for the messages."
  value       = aws_cloudformation_stack.this.outputs["QueueArn"]
}

output "event_bus_arn" {
  description = "Event bus for the events."
  value       = aws_cloudformation_stack.this.outputs["BusArn"]
}

output "api_key_id" {
  description = "ID of an API key. Its value stays in AWS."
  value       = aws_cloudformation_stack.this.outputs["KeyId"]
}
