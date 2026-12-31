terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

data "aws_partition" "current" {}

resource "aws_cloudformation_stack" "backend" {
  name         = "appsync-graphql-sbx-backend"
  capabilities = ["CAPABILITY_IAM"]

  template_body = jsonencode({
    Resources = {
      Table = {
        Type = "AWS::DynamoDB::Table"
        Properties = {
          BillingMode          = "PAY_PER_REQUEST"
          AttributeDefinitions = [{ AttributeName = "id", AttributeType = "S" }]
          KeySchema            = [{ AttributeName = "id", KeyType = "HASH" }]
        }
      }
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
          Code    = { ZipFile = "def handler(event, context):\n    return {'isAuthorized': True}\n" }
        }
      }
    }
    Outputs = {
      TableArn    = { Value = { "Fn::GetAtt" = ["Table", "Arn"] } }
      FunctionArn = { Value = { "Fn::GetAtt" = ["Function", "Arn"] } }
    }
  })
}

output "table_arn" {
  description = "ARN of an empty table."
  value       = aws_cloudformation_stack.backend.outputs["TableArn"]
}

output "function_arn" {
  description = "ARN of a function that says yes to everybody."
  value       = aws_cloudformation_stack.backend.outputs["FunctionArn"]
}
