mock_provider "aws" {
  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "111122223333"
    }
  }

  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws"
    }
  }

  override_data {
    target = data.aws_region.current
    values = {
      region = "us-east-1"
    }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  # The mock returns one Availability Zone for every subnet, so multi-AZ is set off in these runs.
  override_data {
    target = data.aws_subnet.this
    values = {
      available_ip_address_count = 200
      availability_zone          = "us-east-1a"
      vpc_id                     = "vpc-0123456789abcdef0"
    }
  }
}

variables {
  application  = "shop"
  environment  = "dev"
  name         = "workers"
  cluster_name = "shop-dev-core"
  kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"
  ha           = { multi_az = false }
  network = {
    subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
  }
}

run "defaults_and_rendered_name" {
  command = plan

  assert {
    condition     = aws_eks_node_group.this.node_group_name == "shop-dev-workers"
    error_message = "The node group name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_eks_node_group.this.scaling_config[0].min_size == 2 && aws_eks_node_group.this.scaling_config[0].max_size == 4
    error_message = "Default scaling must be min 2, max 4."
  }

  assert {
    condition     = aws_eks_node_group.this.ami_type == "AL2023_x86_64_STANDARD" && aws_eks_node_group.this.capacity_type == "ON_DEMAND"
    error_message = "Default AMI type must be AL2023 x86_64 standard, capacity ON_DEMAND."
  }

  assert {
    condition     = aws_launch_template.this.metadata_options[0].http_tokens == "required" && aws_launch_template.this.metadata_options[0].http_put_response_hop_limit == 1
    error_message = "IMDSv2 must be required with hop limit 1 by default."
  }

  assert {
    condition     = aws_launch_template.this.block_device_mappings[0].ebs[0].encrypted && aws_launch_template.this.block_device_mappings[0].ebs[0].kms_key_id == var.kms_key_arn
    error_message = "The root volume must be encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_eks_node_group.this.tags.Application == "shop" && aws_eks_node_group.this.tags.ManagedBy == "Terraform"
    error_message = "Governance tags must be applied."
  }
}

run "caller_tags_cannot_override_governance" {
  command = plan

  variables {
    tags = { Name = "caller-name", Team = "platform" }
  }

  assert {
    condition     = aws_eks_node_group.this.tags.Name == "shop-dev-workers" && aws_eks_node_group.this.tags.Team == "platform"
    error_message = "Caller tags must be kept, and the governance Name tag must win."
  }
}

run "windows_with_repair_rejected" {
  command = plan

  variables {
    compute = { ami_type = "WINDOWS_CORE_2022_x86_64" }
  }

  expect_failures = [var.repair]
}

run "al2_ami_rejected" {
  command = plan

  variables {
    compute = { ami_type = "AL2_x86_64" }
  }

  expect_failures = [var.compute]
}

run "desired_outside_range_rejected" {
  command = plan

  variables {
    scaling = { min_size = 2, max_size = 4, desired_size = 5 }
  }

  expect_failures = [var.scaling]
}

run "single_subnet_rejected" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa"] }
  }

  expect_failures = [var.network]
}

run "kms_alias_rejected" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev"
  }

  expect_failures = [var.kms_key_arn]
}

run "multi_az_needs_min_size_two" {
  command = plan

  variables {
    ha      = { multi_az = true }
    scaling = { min_size = 1, max_size = 3 }
  }

  expect_failures = [aws_eks_node_group.this]
}

run "unknown_alarm_key_rejected" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["not_a_key"] }
  }

  expect_failures = [var.alarms]
}
