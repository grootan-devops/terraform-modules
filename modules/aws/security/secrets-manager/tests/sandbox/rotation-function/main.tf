terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "secret_arn" {
  description = "Secret that gets a first value, so that it can rotate."
  type        = string
  nullable    = false
}

data "aws_partition" "current" {}

resource "aws_secretsmanager_secret_version" "first" {
  secret_id                = var.secret_arn
  secret_string_wo         = "sandbox-value-1"
  secret_string_wo_version = 1
}

resource "aws_cloudformation_stack" "function" {
  name         = "sm-sbx-rotation"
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
          Code    = { ZipFile = "def handler(event, context):\n    return None\n" }
        }
      }
    }
    Outputs = { Arn = { Value = { "Fn::GetAtt" = ["Function", "Arn"] } } }
  })
}

output "arn" {
  description = "ARN of a function that does nothing, when the secret has a value."
  value       = aws_cloudformation_stack.function.outputs["Arn"]
  depends_on  = [aws_secretsmanager_secret_version.first]
}
