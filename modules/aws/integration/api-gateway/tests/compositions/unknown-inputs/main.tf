terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# Everything the API consumes is created in the same apply, so every ARN and ID below is unknown
# when the API module plans: the key, the Lambda invoke ARNs, the listener, the role, the
# certificate, the VPC, the subnets and the target security group.

resource "aws_kms_key" "logs" {
  description         = "Access logs of shop-dev-orders"
  enable_key_rotation = true
}

resource "aws_lambda_function" "orders" {
  function_name = "shop-dev-orders"
  role          = "arn:aws:iam::111122223333:role/shop-dev-orders"
  runtime       = "python3.13"
  handler       = "index.handler"
  filename      = "orders.zip"
}

resource "aws_lambda_function" "authorizer" {
  function_name = "shop-dev-orders-auth"
  role          = "arn:aws:iam::111122223333:role/shop-dev-orders-auth"
  runtime       = "python3.13"
  handler       = "index.handler"
  filename      = "authorizer.zip"
}

resource "aws_vpc" "this" {
  cidr_block = "10.0.0.0/16"
}

resource "aws_subnet" "a" {
  vpc_id     = aws_vpc.this.id
  cidr_block = "10.0.1.0/24"
}

resource "aws_subnet" "b" {
  vpc_id     = aws_vpc.this.id
  cidr_block = "10.0.2.0/24"
}

resource "aws_security_group" "alb" {
  name   = "shop-dev-inventory-alb"
  vpc_id = aws_vpc.this.id
}

resource "aws_lb_listener" "inventory" {
  load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/inventory/50dc6c495c0c9188"
  port              = 443
  protocol          = "HTTPS"
  certificate_arn   = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      status_code  = "404"
    }
  }
}

resource "aws_iam_role" "sqs" {
  name = "shop-dev-orders-apigw-sqs"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "apigateway.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_acm_certificate" "api" {
  domain_name       = "api.example.com"
  validation_method = "DNS"
}

module "api" {
  source = "../../.."

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = aws_kms_key.logs.arn

  authorizers = {
    partner = {
      lambda = {
        invoke_arn       = aws_lambda_function.authorizer.invoke_arn
        identity_sources = ["$request.header.Authorization"]
      }
    }
  }

  vpc_links = {
    private = {
      network = {
        vpc_id     = aws_vpc.this.id
        subnet_ids = [aws_subnet.a.id, aws_subnet.b.id]
      }
      egress_rules = {
        alb = { security_group_id = aws_security_group.alb.id, port = 443 }
      }
    }
  }

  integrations = {
    orders = { lambda = { invoke_arn = aws_lambda_function.orders.invoke_arn } }
    inventory = {
      load_balancer   = { listener_arn = aws_lb_listener.inventory.arn }
      vpc_link        = "private"
      tls_server_name = "inventory.internal.example.com"
    }
    submit = {
      aws_service = { subtype = "SQS-SendMessage", credentials_arn = aws_iam_role.sqs.arn }
      request_parameters = {
        QueueUrl    = "https://sqs.us-east-1.amazonaws.com/111122223333/orders"
        MessageBody = "$request.body"
      }
    }
  }

  routes = {
    list   = { route_key = "GET /orders", integration = "orders", authorization = { type = "CUSTOM", authorizer = "partner" } }
    stock  = { route_key = "GET /inventory/{sku}", integration = "inventory", authorization = { type = "AWS_IAM" } }
    submit = { route_key = "POST /orders", integration = "submit", authorization = { type = "AWS_IAM" } }
  }

  custom_domains = {
    public = {
      domain_name     = "api.example.com"
      certificate_arn = aws_acm_certificate.api.arn
      mappings        = { root = { stage = "default" } }
    }
  }
}

output "stage_keys" {
  description = "Stage keys of the API; known at plan."
  value       = keys(module.api.stage_arns)
}

output "authorizer_keys" {
  description = "Authorizer keys of the API; known at plan."
  value       = keys(module.api.authorizer_ids)
}

output "vpc_link_keys" {
  description = "Keys of the created VPC links; known at plan."
  value       = keys(module.api.vpc_link_security_group_ids)
}

output "custom_domain_keys" {
  description = "Custom domain keys of the API; known at plan."
  value       = keys(module.api.custom_domains)
}
