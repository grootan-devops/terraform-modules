terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

variable "kms_key_arn" {
  description = "ARN of a symmetric customer managed KMS key in this account and Region (create it with security/kms). Its policy needs statements K1 to K3 from the module README."
  type        = string
}

variable "orders_invoke_arn" {
  description = "Invoke ARN of the orders Lambda function."
  type        = string
}

variable "authorizer_invoke_arn" {
  description = "Invoke ARN of the Lambda authorizer function."
  type        = string
}

variable "cognito_issuer" {
  description = "Cognito user pool issuer URL, https://cognito-idp.<region>.amazonaws.com/<user pool ID>."
  type        = string
}

variable "cognito_client_id" {
  description = "Cognito app client ID, the JWT audience."
  type        = string
}

variable "inventory_listener_arn" {
  description = "ARN of the internal ALB HTTPS listener in front of the inventory service."
  type        = string
}

variable "inventory_alb_security_group_id" {
  description = "Security group of the internal ALB. Allow ingress from module.api.vpc_link_security_group_ids[\"private\"] on 443."
  type        = string
}

variable "vpc_id" {
  description = "VPC of the internal ALB."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnets in vpc_id for the VPC link, one per Availability Zone."
  type        = list(string)
}

variable "queue_url" {
  description = "URL of the SQS queue that receives submitted orders."
  type        = string
}

variable "sqs_send_role_arn" {
  description = "IAM role API Gateway assumes to call sqs:SendMessage (trust apigateway.amazonaws.com)."
  type        = string
}

variable "certificate_arn" {
  description = "ACM certificate for api.example.com in this Region."
  type        = string
}

variable "alarm_topic_arn" {
  description = "SNS topic for alarm notifications."
  type        = string
}

module "api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = var.kms_key_arn
  tags        = { Team = "commerce" }

  api = {
    description                  = "Orders API"
    disable_execute_api_endpoint = true
    cors = {
      allow_origins = ["https://shop.example.com"]
      allow_methods = ["GET", "POST"]
      allow_headers = ["authorization", "content-type"]
      max_age       = 300
    }
  }

  authorizers = {
    cognito = {
      jwt = {
        issuer   = var.cognito_issuer
        audience = [var.cognito_client_id]
      }
    }
    partner = {
      lambda = {
        invoke_arn            = var.authorizer_invoke_arn
        identity_sources      = ["$request.header.Authorization"]
        simple_responses      = true
        result_ttl_in_seconds = 300
      }
    }
  }

  vpc_links = {
    private = {
      network = {
        vpc_id     = var.vpc_id
        subnet_ids = var.private_subnet_ids
      }
      egress_rules = {
        inventory_alb = { security_group_id = var.inventory_alb_security_group_id, port = 443 }
      }
    }
  }

  integrations = {
    orders = {
      lambda               = { invoke_arn = var.orders_invoke_arn }
      timeout_milliseconds = 10000
    }
    inventory = {
      load_balancer   = { listener_arn = var.inventory_listener_arn }
      vpc_link        = "private"
      tls_server_name = "inventory.internal.example.com"
    }
    submit = {
      aws_service = {
        subtype         = "SQS-SendMessage"
        credentials_arn = var.sqs_send_role_arn
      }
      request_parameters = {
        QueueUrl    = var.queue_url
        MessageBody = "$request.body"
      }
    }
  }

  routes = {
    list_orders = {
      route_key     = "GET /orders"
      integration   = "orders"
      authorization = { type = "JWT", authorizer = "cognito", scopes = ["orders/read"] }
    }
    submit_order = {
      route_key     = "POST /orders"
      integration   = "submit"
      authorization = { type = "JWT", authorizer = "cognito", scopes = ["orders/write"] }
    }
    stock = {
      route_key     = "GET /inventory/{sku}"
      integration   = "inventory"
      authorization = { type = "CUSTOM", authorizer = "partner" }
    }
  }

  stages = {
    default = {
      name                     = "$default"
      detailed_metrics_enabled = true
      throttling               = { rate_limit = 200, burst_limit = 400 }
      route_settings = {
        submit = { route_key = "POST /orders", throttling_rate_limit = 50, throttling_burst_limit = 100 }
      }
    }
  }

  custom_domains = {
    public = {
      domain_name     = "api.example.com"
      certificate_arn = var.certificate_arn
      mappings = {
        root = { stage = "default" }
      }
    }
  }

  logging = {
    retention_in_days = 365
  }

  alarms = {
    create        = true
    sns_topic_arn = var.alarm_topic_arn
    thresholds    = { http_4xx__default = 500 }
  }
}

output "custom_domain_alias" {
  description = "Create a Route 53 alias record for api.example.com to this target."
  value       = module.api.custom_domains["public"]
}

output "vpc_link_security_group_id" {
  description = "Allow ingress from this security group on the inventory ALB."
  value       = module.api.vpc_link_security_group_ids["private"]
}
