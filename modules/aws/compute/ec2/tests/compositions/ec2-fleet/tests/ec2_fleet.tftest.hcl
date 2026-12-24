# Plan-only composition test. override_during = plan makes the mocked computed values (key ARN,
# security group and launch template IDs, alarm ARNs) known at plan, so nothing is applied, even in
# memory. Needs Terraform 1.11 or later. The EC2 module's inline key check (data.aws_kms_key) reads a key
# created in the same plan, so Terraform defers that read, its postconditions and the kms_key_arn output
# to apply (spec R16); this test does not assert them.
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
      root_device_type = "ebs"
      root_device_name = "/dev/xvda"
      block_device_mappings = [
        { device_name = "/dev/xvda", ebs = { volume_size = "8", volume_type = "gp3", encrypted = "false" }, no_device = "", virtual_name = "" },
      ]
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id                  = "vpc-0123456789abcdef0"
      map_public_ip_on_launch = false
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

  mock_data "aws_lb_target_group" {
    defaults = {
      vpc_id = "vpc-0123456789abcdef0"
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

  mock_resource "aws_security_group" {
    defaults = {
      id = "sg-0aaaaaaaaaaaaaaa0"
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

# network/vpc under mock: its subnet IDs would be random strings that fail the EC2 subnet ID checks,
# so its outputs are pinned. network/vpc has its own unit and composition tests.
override_module {
  target = module.vpc
  outputs = {
    id         = "vpc-0123456789abcdef0"
    subnet_ids = { public = ["subnet-0aaaaaaaaaaaaaa01", "subnet-0aaaaaaaaaaaaaa02", "subnet-0aaaaaaaaaaaaaa03"], private = ["subnet-0bbbbbbbbbbbbbb01", "subnet-0bbbbbbbbbbbbbb02", "subnet-0bbbbbbbbbbbbbb03"], intra = [] }
  }
}

override_module {
  target = module.ec2.module.backup
  outputs = {
    id                   = "orders-dev-web"
    arn                  = "arn:aws:backup:us-east-1:111122223333:backup-vault:orders-dev-web"
    plan_ids             = { volumes = "00000000-1111-2222-3333-444444444444" }
    plan_arns            = { volumes = "arn:aws:backup:us-east-1:111122223333:backup-plan:00000000-1111-2222-3333-444444444444" }
    role_arn             = "arn:aws:iam::111122223333:role/orders-dev-web-backup-jobs"
    air_gapped_vault_arn = null
    alarm_arns           = {}
    alert_rule_arns      = {}
  }
}

run "fleet_composition" {
  command = plan

  assert {
    condition     = length(output.private_subnet_ids) == 3 && output.ec2.security_group_id == "sg-0aaaaaaaaaaaaaaa0"
    error_message = "The private subnets of network/vpc feed the group; the module security group is created."
  }

  assert {
    condition     = output.ec2.role_arn == "arn:aws:iam::111122223333:role/orders-dev-web"
    error_message = "The instance role comes from security/iam/role."
  }

  assert {
    condition     = toset(keys(output.ec2.alarm_arns)) == toset(["in_service_instances_low", "max_capacity_reached", "status_check_failed", "cpu_high"])
    error_message = "The real alarm module accepts and creates the four alarm keys."
  }

  assert {
    condition     = output.ec2.backup_tag == { key = "Backup", value = output.ec2.name } && output.ec2.backup_plan_arn != null
    error_message = "The backup selection tag equals the rendered name carried by the volume tag specification."
  }

  assert {
    condition     = output.ec2.autoscaling_group_name == "orders-dev-web" && output.ec2.launch_template_id == "lt-0123456789abcdef0"
    error_message = "autoscaling_group_name and launch_template_id are available to consumers."
  }

  assert {
    condition     = output.key_user_arns == ["arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"] && !contains(output.key_user_arns, output.ec2.role_arn)
    error_message = "The key policy names the Auto Scaling service-linked role, not the instance role (no cycle)."
  }
}
