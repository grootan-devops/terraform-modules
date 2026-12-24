mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_ssm_parameter" {
    defaults = {
      type           = "String"
      insecure_value = "ami-0123456789abcdef0"
      value          = "ami-0123456789abcdef0"
    }
  }

  mock_data "aws_ami" {
    defaults = {
      id               = "ami-0123456789abcdef0"
      image_id         = "ami-0123456789abcdef0"
      state            = "available"
      architecture     = "x86_64"
      platform_details = "Linux/UNIX"
      root_device_type = "ebs"
      root_device_name = "/dev/xvda"
      block_device_mappings = [
        { device_name = "/dev/xvda", ebs = { volume_size = "8", volume_type = "gp3", encrypted = "false" }, no_device = "", virtual_name = "" },
      ]
    }
  }


  mock_data "aws_ec2_instance_type" {
    defaults = {
      supported_architectures     = ["x86_64"]
      ebs_encryption_support      = "supported"
      supported_root_device_types = ["ebs"]
      supported_usages_classes    = ["on-demand", "spot"]
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-web"
    }
  }

  mock_resource "aws_launch_template" {
    defaults = {
      id             = "lt-0123456789abcdef0"
      latest_version = 1
    }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = {
      id = "orders-dev-web"
    }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = {
      arn = "arn:aws:iam::111122223333:instance-profile/orders-dev-web"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-web-mock"
    }
  }
}

override_module {
  target = module.vpc
  outputs = {
    id         = "vpc-0123456789abcdef0"
    subnet_ids = { public = ["subnet-0aaaaaaaaaaaaaa01", "subnet-0aaaaaaaaaaaaaa02", "subnet-0aaaaaaaaaaaaaa03"], private = ["subnet-0bbbbbbbbbbbbbb01", "subnet-0bbbbbbbbbbbbbb02", "subnet-0bbbbbbbbbbbbbb03"], intra = [] }
  }
}

run "fleet_composition" {
  command = plan

  override_data {
    target          = module.ec2.data.aws_subnet.this[0]
    override_during = plan
    values          = { availability_zone = "us-east-1a" }
  }

  override_data {
    target          = module.ec2.data.aws_subnet.this[1]
    override_during = plan
    values          = { availability_zone = "us-east-1b" }
  }

  override_data {
    target          = module.ec2.data.aws_subnet.this[2]
    override_during = plan
    values          = { availability_zone = "us-east-1c" }
  }

  assert {
    condition     = length(output.private_subnet_ids) == 3 && output.ec2.id == "orders-dev-web" && output.ec2.launch_template_id == "lt-0123456789abcdef0"
    error_message = "The private subnets of network/vpc must feed the group."
  }

  assert {
    condition     = output.ec2.role_arn == "arn:aws:iam::111122223333:role/orders-dev-web"
    error_message = "The role of the servers must come from security/iam/role."
  }

  assert {
    condition     = jsonencode(keys(output.ec2.alarm_arns)) == jsonencode(["cpu", "disk_check", "max_size_reached", "servers_low", "status_check"])
    error_message = "The alarm module must take the alarms of a group."
  }

  assert {
    condition     = jsonencode(output.key_user_arns) == jsonencode(["arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"])
    error_message = "The key must allow the Auto Scaling role, and not depend on the servers."
  }
}
