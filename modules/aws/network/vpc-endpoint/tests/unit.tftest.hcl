# Unit tests with a mock provider. Run with: terraform test (from the module root). Creates nothing.

mock_provider "aws" {
  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-0123456789abcdef0"
      availability_zone = "us-east-1a"
    }
  }

  mock_resource "aws_vpc_endpoint" {
    defaults = {
      arn                   = "arn:aws:ec2:us-east-1:111122223333:vpc-endpoint/vpce-0123456789abcdef0"
      network_interface_ids = []
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "network"
  network = {
    vpc_id          = "vpc-0123456789abcdef0"
    subnet_ids      = ["subnet-0123456789abcdef0"]
    route_table_ids = ["rtb-0123456789abcdef0"]
  }
  endpoints = {
    s3 = {
      service_name = "com.amazonaws.us-east-1.s3"
      type         = "Gateway"
      policy       = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"AWS\":\"arn:aws:iam::111122223333:role/api\"},\"Action\":\"s3:GetObject\",\"Resource\":\"arn:aws:s3:::orders-dev/*\"}]}"
    }
  }
}

run "gateway_endpoint_defaults" {
  command = plan

  assert {
    condition     = aws_vpc_endpoint.this["s3"].vpc_endpoint_type == "Gateway"
    error_message = "The s3 endpoint must be a Gateway endpoint."
  }

  assert {
    condition     = aws_vpc_endpoint.this["s3"].tags["Name"] == "orders-dev-network-s3"
    error_message = "The Name tag must be the rendered name and the endpoint label."
  }

  assert {
    condition     = aws_vpc_endpoint.this["s3"].tags["ManagedBy"] == "Terraform"
    error_message = "ManagedBy must be Terraform."
  }
}

run "interface_endpoint_private_dns" {
  command = plan

  variables {
    endpoints = {
      ssm = {
        service_name       = "com.amazonaws.us-east-1.ssm"
        type               = "Interface"
        policy             = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"AWS\":\"arn:aws:iam::111122223333:role/api\"},\"Action\":\"ssm:GetParameter\",\"Resource\":\"*\"}]}"
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  assert {
    condition     = aws_vpc_endpoint.this["ssm"].private_dns_enabled == true
    error_message = "Interface endpoints must have private DNS on."
  }
}

run "rejects_interface_without_private_dns" {
  command = plan

  variables {
    endpoints = {
      ssm = {
        service_name        = "com.amazonaws.us-east-1.ssm"
        type                = "Interface"
        policy              = "{}"
        private_dns_enabled = false
        security_group_ids  = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.endpoints]
}

run "rejects_gateway_for_other_service" {
  command = plan

  variables {
    endpoints = {
      ssm = {
        service_name = "com.amazonaws.us-east-1.ssm"
        type         = "Gateway"
        policy       = "{}"
      }
    }
  }

  expect_failures = [var.endpoints]
}

run "rejects_wildcard_policy" {
  command = plan

  variables {
    endpoints = {
      s3 = {
        service_name = "com.amazonaws.us-east-1.s3"
        type         = "Gateway"
        policy       = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":\"*\",\"Action\":\"s3:*\",\"Resource\":\"*\"}]}"
      }
    }
  }

  expect_failures = [aws_vpc_endpoint.this]
}

run "rejects_bad_vpc_id" {
  command = plan

  variables {
    network = {
      vpc_id = "vpc-XYZ"
    }
  }

  expect_failures = [var.network]
}
