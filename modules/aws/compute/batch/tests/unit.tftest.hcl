mock_provider "aws" {
  mock_resource "aws_batch_compute_environment" {
    defaults = {
      arn = "arn:aws:batch:us-east-1:111122223333:compute-environment/shop-dev-batch-default"
    }
  }

  mock_resource "aws_batch_job_queue" {
    defaults = {
      arn = "arn:aws:batch:us-east-1:111122223333:job-queue/shop-dev-batch-default"
    }
  }

  mock_resource "aws_batch_job_definition" {
    defaults = {
      arn = "arn:aws:batch:us-east-1:111122223333:job-definition/shop-dev-batch-worker:1"
    }
  }

  mock_resource "aws_batch_scheduling_policy" {
    defaults = {
      arn = "arn:aws:batch:us-east-1:111122223333:scheduling-policy/shop-dev-batch-fair"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/shop-dev-batch-batch-exec"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/batch/shop-dev-batch:*"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_region" {
    defaults = {
      name = "us-east-1"
      id   = "us-east-1"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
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
  name        = "batch"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  compute_environments = {
    default = {
      subnets            = ["subnet-0123456789abcdef0"]
      security_group_ids = ["sg-0123456789abcdef0"]
    }
  }
  scheduling_policies = {
    fair = {
      share_distribution = [{ share_identifier = "reports", weight_factor = 2 }]
    }
  }
  job_queues = {
    default = {
      priority                 = 10
      compute_environment_keys = ["default"]
      scheduling_policy_key    = "fair"
    }
  }
  job_definitions = {
    worker = {
      image       = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker:1.2.3"
      vcpu        = 1
      memory_mib  = 2048
      environment = { LOG_LEVEL = "info" }
      secrets     = { DB_PASSWORD = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/dev/db-AbCdEf" }
    }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_batch_compute_environment.this["default"].name == "shop-dev-batch-default" && aws_batch_compute_environment.this["default"].type == "MANAGED"
    error_message = "The compute environment must be named <rendered name>-<key> and be MANAGED."
  }

  assert {
    condition     = aws_batch_compute_environment.this["default"].compute_resources[0].type == "FARGATE"
    error_message = "Compute environments must default to FARGATE, not FARGATE_SPOT."
  }

  assert {
    condition = aws_batch_compute_environment.this["default"].tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-batch-default"
      ManagedBy   = "Terraform"
    })
    error_message = "The compute environment must carry exactly the four governance tags."
  }

  assert {
    condition     = aws_cloudwatch_log_group.this["this"].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab" && aws_cloudwatch_log_group.this["this"].retention_in_days == 30
    error_message = "The job log group must be encrypted with kms_key_arn and keep logs for 30 days by default."
  }

  assert {
    condition     = aws_iam_role.execution.name == "shop-dev-batch-batch-exec"
    error_message = "The execution role must be named <rendered name>-batch-exec."
  }

  assert {
    condition     = aws_batch_job_definition.this["worker"].platform_capabilities[0] == "FARGATE" && aws_batch_job_definition.this["worker"].type == "container"
    error_message = "Job definitions must be container jobs on FARGATE."
  }

  assert {
    condition     = jsondecode(aws_batch_job_definition.this["worker"].container_properties).executionRoleArn == "arn:aws:iam::111122223333:role/shop-dev-batch-batch-exec"
    error_message = "The job definition must use the module execution role."
  }

  assert {
    condition     = jsondecode(aws_batch_job_definition.this["worker"].container_properties).secrets[0].valueFrom == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/dev/db-AbCdEf"
    error_message = "Secrets must be passed by ARN in the secrets list."
  }

  assert {
    condition     = jsondecode(aws_batch_job_definition.this["worker"].container_properties).readonlyRootFilesystem == true
    error_message = "readonlyRootFilesystem must default to true."
  }

  assert {
    condition     = aws_batch_job_queue.this["default"].scheduling_policy_arn == aws_batch_scheduling_policy.this["fair"].arn
    error_message = "The job queue must reference its scheduling policy."
  }
}

run "fargate_spot_and_ecr_only_policy" {
  command = apply

  variables {
    compute_environments = {
      spot = {
        subnets            = ["subnet-0123456789abcdef0"]
        security_group_ids = ["sg-0123456789abcdef0"]
        fargate_spot       = true
      }
    }
    job_queues = {
      spot = {
        priority                 = 1
        compute_environment_keys = ["spot"]
      }
    }
    job_definitions = {
      worker = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker@sha256:0123456789abcdef"
      }
    }
  }

  assert {
    condition     = aws_batch_compute_environment.this["spot"].compute_resources[0].type == "FARGATE_SPOT"
    error_message = "fargate_spot must select FARGATE_SPOT."
  }

  assert {
    condition     = aws_batch_job_queue.this["spot"].scheduling_policy_arn == null
    error_message = "A queue without a scheduling_policy_key must have no scheduling policy."
  }
}

run "rejects_invalid_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "rejects_kms_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-batch"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_bad_fargate_memory_pair" {
  command = plan

  variables {
    job_definitions = {
      worker = {
        image      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker:1.2.3"
        vcpu       = 0.25
        memory_mib = 4096
      }
    }
  }

  expect_failures = [var.job_definitions]
}

run "rejects_plain_secret_value" {
  command = plan

  variables {
    job_definitions = {
      worker = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/worker:1.2.3"
        secrets = { DB_PASSWORD = "hunter2" }
      }
    }
  }

  expect_failures = [var.job_definitions]
}

run "rejects_unknown_compute_environment_in_queue" {
  command = plan

  variables {
    job_queues = {
      default = {
        priority                 = 10
        compute_environment_keys = ["missing"]
      }
    }
  }

  expect_failures = [var.job_queues]
}

run "rejects_bad_subnet_id" {
  command = plan

  variables {
    compute_environments = {
      default = {
        subnets            = ["vpc-0123"]
        security_group_ids = ["sg-0123456789abcdef0"]
      }
    }
  }

  expect_failures = [var.compute_environments]
}

run "rejects_long_prefix" {
  command = plan

  variables {
    name = "a-very-long-batch-name-that-goes-on-and-on-and-on-to-exceed-the-limit-of-the-prefix"
  }

  expect_failures = [var.name]
}
