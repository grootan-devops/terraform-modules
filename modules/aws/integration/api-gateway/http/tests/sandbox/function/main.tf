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

resource "aws_cloudformation_stack" "function" {
  name         = "http-sbx-function"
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
          Timeout = 60
          Role    = { "Fn::GetAtt" = ["Role", "Arn"] }
          Code    = { ZipFile = file("${path.module}/index.py") }
        }
      }
    }
    Outputs = { Arn = { Value = { "Fn::GetAtt" = ["Function", "Arn"] } } }
  })
}

output "arn" {
  description = "ARN of a function that answers ok, allows every caller, and can call an HTTP or WebSocket address."
  value       = aws_cloudformation_stack.function.outputs["Arn"]
}
