# Composition test: the API consumes a KMS key, Lambda functions, a listener, a role, a certificate,
# a VPC, subnets and a security group that are created in the same apply. Under the mock provider
# their computed attributes stay unknown during plan, which is what a real first apply sees.
# Run from this directory: terraform init && terraform test

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLE"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0f0e0d0c-0b0a-4908-8706-050403020100"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_data "aws_subnets" {
    defaults = {
      ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
    }
  }

  # The provider validates these ARNs at apply, so the mocks return well-formed ones.
  mock_resource "aws_apigatewayv2_api" {
    defaults = {
      id            = "a1b2c3d4e5"
      arn           = "arn:aws:apigateway:us-east-1::/apis/a1b2c3d4e5"
      execution_arn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5"
      api_endpoint  = "https://a1b2c3d4e5.execute-api.us-east-1.amazonaws.com"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/apigateway/shop-dev-orders"
    }
  }
}

# Values the created resources get at apply. Overrides apply only at apply, so plan stays unknown.
override_resource {
  target = aws_kms_key.logs
  values = {
    arn    = "arn:aws:kms:us-east-1:111122223333:key/0f0e0d0c-0b0a-4908-8706-050403020100"
    key_id = "0f0e0d0c-0b0a-4908-8706-050403020100"
  }
}

override_resource {
  target = aws_lambda_function.orders
  values = {
    arn        = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-orders"
    invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:shop-dev-orders/invocations"
  }
}

override_resource {
  target = aws_lambda_function.authorizer
  values = {
    arn        = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-orders-auth"
    invoke_arn = "arn:aws:apigateway:us-east-1:lambda:path/2015-03-31/functions/arn:aws:lambda:us-east-1:111122223333:function:shop-dev-orders-auth/invocations"
  }
}

override_resource {
  target = aws_vpc.this
  values = {
    id = "vpc-0123456789abcdef0"
  }
}

override_resource {
  target = aws_subnet.a
  values = {
    id = "subnet-0aaaaaaaaaaaaaaaa"
  }
}

override_resource {
  target = aws_subnet.b
  values = {
    id = "subnet-0bbbbbbbbbbbbbbbb"
  }
}

override_resource {
  target = aws_security_group.alb
  values = {
    id = "sg-0123456789abcdef0"
  }
}

override_resource {
  target = aws_lb_listener.inventory
  values = {
    arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/inventory/50dc6c495c0c9188/f2f7dc8efc522ab2"
  }
}

override_resource {
  target = aws_iam_role.sqs
  values = {
    arn = "arn:aws:iam::111122223333:role/shop-dev-orders-apigw-sqs"
  }
}

override_resource {
  target = aws_acm_certificate.api
  values = {
    arn = "arn:aws:acm:us-east-1:111122223333:certificate/12345678-1234-1234-1234-123456789012"
  }
}

# Blocker 1 and 2: unknown invoke ARNs, listener, role, certificate, VPC and subnet IDs must plan.
# Lambda permissions are keyed by which integrations set lambda, and the subnet check is keyed by
# the vpc_links key, so no for_each depends on an unknown value.
run "plan_with_unknown_inputs" {
  command = plan

  assert {
    condition     = output.stage_keys == ["default"] && output.authorizer_keys == ["partner"] && output.vpc_link_keys == ["private"] && output.custom_domain_keys == ["public"]
    error_message = "The API must plan its stage, authorizer, VPC link and domain while their inputs are unknown."
  }
}

run "apply_with_known_values" {
  command = apply

  assert {
    condition     = output.stage_keys == ["default"] && output.vpc_link_keys == ["private"]
    error_message = "The API must apply once the consumed values are known and pass every check."
  }
}

# The negative cases (a subnet outside the VPC, a function or role in another account) cannot run
# here: terraform test only expects failures from objects of the root module, and these checks sit
# in module.api. The same preconditions are tested with known values in ../../unit.tftest.hcl
# (v20_subnet_in_other_vpc, v05_target_in_other_account and the *_in_other_account runs).
