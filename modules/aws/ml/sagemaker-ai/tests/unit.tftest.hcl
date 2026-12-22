mock_provider "aws" {
  mock_resource "aws_sagemaker_domain" {
    defaults = {
      id  = "d-abc123def456"
      arn = "arn:aws:sagemaker:us-east-1:111122223333:domain/d-abc123def456"
    }
  }

  mock_resource "aws_sagemaker_model" {
    defaults = {
      name = "shop-dev-ml-model"
      arn  = "arn:aws:sagemaker:us-east-1:111122223333:model/shop-dev-ml-model"
    }
  }

  mock_resource "aws_sagemaker_endpoint_configuration" {
    defaults = {
      name = "shop-dev-ml-config"
      arn  = "arn:aws:sagemaker:us-east-1:111122223333:endpoint-config/shop-dev-ml-config"
    }
  }

  mock_resource "aws_sagemaker_endpoint" {
    defaults = {
      id   = "shop-dev-ml"
      name = "shop-dev-ml"
      arn  = "arn:aws:sagemaker:us-east-1:111122223333:endpoint/shop-dev-ml"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "ml"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  network = {
    vpc_id             = "vpc-0a1b2c3d4e5f60708"
    subnet_ids         = ["subnet-0a1b2c3d", "subnet-1a2b3c4d"]
    security_group_ids = ["sg-0a1b2c3d"]
  }
  domain = {
    create             = true
    execution_role_arn = "arn:aws:iam::111122223333:role/sagemaker-domain"
  }
  endpoint = {
    create             = true
    execution_role_arn = "arn:aws:iam::111122223333:role/sagemaker-endpoint"
    model = {
      image_uri      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/inference:1.0"
      model_data_url = "s3://shop-dev-models/model.tar.gz"
    }
  }
}

run "defaults_are_vpc_only" {
  command = plan

  assert {
    condition     = aws_sagemaker_domain.this["this"].app_network_access_type == "VpcOnly"
    error_message = "The domain must use VpcOnly network access."
  }

  assert {
    condition     = aws_sagemaker_model.this["this"].enable_network_isolation == true
    error_message = "Network isolation must be on by default for the endpoint model."
  }

  assert {
    condition     = aws_sagemaker_model.this["this"].vpc_config[0].subnets == tolist(["subnet-0a1b2c3d", "subnet-1a2b3c4d"])
    error_message = "The model must run in the caller's subnets."
  }

  assert {
    condition     = aws_sagemaker_endpoint_configuration.this["this"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "The endpoint configuration must use the caller's KMS key."
  }

  assert {
    condition     = output.name == "shop-dev-ml"
    error_message = "The rendered name must be <application>-<environment>-<name>."
  }
}

run "endpoint_only" {
  command = plan

  variables {
    domain = {
      create = false
    }
  }

  assert {
    condition     = length(aws_sagemaker_domain.this) == 0
    error_message = "domain.create = false must create no domain."
  }

  assert {
    condition     = output.id == "shop-dev-ml"
    error_message = "With no domain, the primary id must be the endpoint."
  }
}

run "rejects_alias_kms_key" {
  command = plan

  variables {
    kms_key_arn = "alias/ml"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_endpoint_without_security_groups" {
  command = plan

  variables {
    network = {
      vpc_id             = "vpc-0a1b2c3d4e5f60708"
      subnet_ids         = ["subnet-0a1b2c3d"]
      security_group_ids = []
    }
  }

  expect_failures = [var.network]
}

run "rejects_domain_without_execution_role" {
  command = plan

  variables {
    domain = {
      create = true
    }
  }

  expect_failures = [var.domain]
}

run "rejects_nothing_to_create" {
  command = plan

  variables {
    domain = {
      create = false
    }
    endpoint = {
      create = false
    }
  }

  expect_failures = [var.domain]
}

run "rejects_alarms_without_endpoint" {
  command = plan

  variables {
    endpoint = {
      create = false
    }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops"
    }
  }

  expect_failures = [var.alarms]
}

run "rejects_long_rendered_name" {
  command = plan

  variables {
    name = "a-very-long-endpoint-name-that-pushes-the-rendered-name-past-the-limit-of-fifty-six"
  }

  expect_failures = [var.name]
}
