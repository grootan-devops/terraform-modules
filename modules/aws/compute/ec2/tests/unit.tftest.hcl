variables {
  application        = "shop"
  environment        = "prod"
  name               = "web"
  instance_type      = "t4g.small"
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  single             = { subnet_id = "subnet-0a1b2c3d4e5f60001" }
}

mock_provider "aws" {


  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_cloudcontrolapi_resource" {
    defaults = { id = "arn:aws:ec2:us-east-1:111122223333:instance-event-window/iew-0abcdef1234567890" }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "new_image"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0bbbbbbbbbbbbbbb2" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0bbbbbbbbbbbbbbb2", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "other_zone"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1b" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "intel_only"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["x86_64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "no_spot"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "image_gone"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "deregistered", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "secret_parameter"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "SecureString", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "key_disabled"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Disabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "key_wrong_spec"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "key_other_region"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "more_disks"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvda", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [{ device_name = "/dev/sdz", ebs = { volume_size = "8" }, no_device = "", virtual_name = "" }] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

mock_provider "aws" {
  alias = "root_b"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_subnet" {
    defaults = { availability_zone = "us-east-1a" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_ssm_parameter" {
    defaults = { type = "String", insecure_value = "ami-0aaaaaaaaaaaaaaa1" }
  }

  mock_data "aws_ami" {
    defaults = { id = "ami-0aaaaaaaaaaaaaaa1", state = "available", root_device_type = "ebs", root_device_name = "/dev/xvdb", architecture = "arm64", platform_details = "Linux/UNIX", block_device_mappings = [] }
  }

  mock_data "aws_ec2_instance_type" {
    defaults = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"] }
  }

  mock_resource "aws_instance" {
    defaults = { id = "i-0123456789abcdef0", arn = "arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0" }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = { arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_placement_group" {
    defaults = { arn = "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web" }
  }

  mock_resource "aws_ec2_capacity_reservation" {
    defaults = { id = "cr-0123456789abcdef0" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_backup_selection" {
    defaults = { id = "selection" }
  }
}

run "single_defaults" {
  command = apply

  assert {
    condition     = length(aws_launch_template.this) == 0 && length(aws_autoscaling_group.this) == 0 && length(aws_instance.this) == 1
    error_message = "A single server must have no template and no group."
  }

  assert {
    condition     = aws_instance.this["this"].ami == "ami-0aaaaaaaaaaaaaaa1" && aws_instance.this["this"].instance_type == "t4g.small" && local.key_name == null && aws_instance.this["this"].disable_api_termination && aws_instance.this["this"].monitoring == false
    error_message = "The server needs the newest image, its type, no key and termination protection."
  }

  assert {
    condition     = data.aws_ssm_parameter.image[0].name == "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
    error_message = "A Graviton type must take the ARM image."
  }

  assert {
    condition     = aws_instance.this["this"].metadata_options[0].http_tokens == "required" && aws_instance.this["this"].metadata_options[0].http_put_response_hop_limit == 1 && aws_instance.this["this"].metadata_options[0].instance_metadata_tags == "disabled"
    error_message = "Only IMDSv2 is allowed."
  }

  assert {
    condition     = aws_instance.this["this"].root_block_device[0].encrypted && aws_instance.this["this"].root_block_device[0].kms_key_id == var.kms_key_arn && aws_instance.this["this"].root_block_device[0].volume_type == "gp3"
    error_message = "The system disk must be gp3 and encrypted with the key."
  }

  assert {
    condition     = aws_instance.this["this"].maintenance_options[0].auto_recovery == "default"
    error_message = "Recovery must be on."
  }

  assert {
    condition     = !aws_instance.this["this"].enclave_options[0].enabled && !aws_instance.this["this"].disable_api_stop && local.primary_ipv6 == null && local.cpu_switches.sev_snp == null && aws_instance.this["this"].metadata_options[0].http_protocol_ipv6 == "disabled"
    error_message = "Extra settings of the processor and the network must be off."
  }

  assert {
    condition     = one(aws_instance.this["this"].primary_network_interface[*].network_interface_id) == aws_network_interface.this["this"].id && aws_network_interface.this["this"].subnet_id == "subnet-0a1b2c3d4e5f60001" && aws_network_interface.this["this"].security_groups == toset(["sg-0a1b2c3d4e5f60001"])
    error_message = "The server must use its own network card with the security group."
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.maintenance) == 0 && length(module.maintenance_role) == 0 && length(aws_scheduler_schedule.maintenance) == 0
    error_message = "Without maintenance_times AWS chooses the time, and nothing is made."
  }

  assert {
    condition     = length(aws_eip.this) == 0 && length(aws_eip_association.this) == 0 && length(aws_ebs_volume.this) == 0 && length(aws_scheduler_schedule.this) == 0 && length(aws_backup_selection.this) == 0
    error_message = "Extras must be off."
  }

  assert {
    condition     = jsonencode(local.managed_policy_arns) == jsonencode(["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"])
    error_message = "The role must allow Session Manager."
  }

  assert {
    condition     = aws_instance.this["this"].tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-web", ManagedBy = "Terraform" })
    error_message = "The server needs the governance tags."
  }

  assert {
    condition     = output.id == "i-0123456789abcdef0" && output.launch_template_id == null && output.public_ip == null && length(output.alarm_arns) == 0 && length(output.data_disk_ids) == 0
    error_message = "The outputs must name the server."
  }
}

run "new_image_keeps_the_server" {
  command = apply

  providers = {
    aws = aws.new_image
  }

  assert {
    condition     = data.aws_ami.this.id == "ami-0bbbbbbbbbbbbbbb2" && aws_instance.this["this"].ami == "ami-0aaaaaaaaaaaaaaa1"
    error_message = "A newer Amazon Linux must not replace a single server."
  }
}

run "chosen_image_replaces_the_server" {
  command = apply

  variables {
    image = { id = "ami-0ccccccccccccccc3" }
  }

  assert {
    condition     = aws_instance.this["this"].ami == "ami-0ccccccccccccccc3"
    error_message = "An image that the caller sets must replace the server."
  }
}

run "single_with_everything" {
  command = apply

  variables {
    tags                     = { Team = "ops" }
    instance_type            = "t3.small"
    image                    = { id = "ami-0ccccccccccccccc3", owner_id = "444455556666" }
    user_data                = "#!/bin/bash\necho hello\n"
    key_name                 = "ops"
    target_group_arns        = { web = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/web/0123456789abcdef" }
    session_manager          = false
    managed_policy_arns      = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"]
    inline_policies          = { queue = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"sqs:SendMessage\",\"Resource\":\"*\"}]}" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    root_disk                = { size = 20, iops = 4000, throughput = 250 }
    metadata                 = { hop_limit = 2, tags = true }
    cpu_credits              = "standard"
    detailed_monitoring      = true
    placement                = { strategy = "cluster", tenancy = "dedicated" }
    capacity_reservation     = { create = true }
    backup                   = { plan_id = "plan", role_arn = "arn:aws:iam::111122223333:role/backup" }
    alarms                   = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", thresholds = { cpu = 70 } }
    alerts                   = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }, quiet = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", events = ["running"], enabled = false } }
    data_disks = {
      files = { device_name = "/dev/sdf", size = 100 }
      old   = { device_name = "/dev/sdg", snapshot_id = "snap-0123456789abcdef0", type = "io2", iops = 500 }
    }
    single = {
      subnet_id              = "subnet-0a1b2c3d4e5f60001"
      private_ip             = "10.0.1.10"
      elastic_ip             = {}
      network_cards          = { admin = { index = 1, subnet_id = "subnet-0a1b2c3d4e5f60002", security_group_ids = ["sg-0a1b2c3d4e5f60002"], private_ip = "10.0.2.10" } }
      source_dest_check      = false
      termination_protection = false
      recovery               = false
      replace_on_user_data   = true
      schedule               = { start = "cron(0 7 ? * MON-FRI *)", stop = "cron(0 19 ? * MON-FRI *)", timezone = "Europe/Dublin" }
    }
  }

  assert {
    condition     = aws_instance.this["this"].key_name == "ops" && aws_instance.this["this"].user_data == var.user_data && aws_instance.this["this"].user_data_replace_on_change && aws_instance.this["this"].monitoring && !aws_instance.this["this"].disable_api_termination && aws_instance.this["this"].maintenance_options[0].auto_recovery == "disabled"
    error_message = "The server settings must reach the server."
  }

  assert {
    condition     = aws_instance.this["this"].root_block_device[0].volume_size == 20 && aws_instance.this["this"].root_block_device[0].iops == 4000 && aws_instance.this["this"].root_block_device[0].throughput == 250
    error_message = "The system disk must have its size and speed."
  }

  assert {
    condition     = aws_instance.this["this"].metadata_options[0].http_put_response_hop_limit == 2 && aws_instance.this["this"].metadata_options[0].instance_metadata_tags == "enabled" && aws_instance.this["this"].credit_specification[0].cpu_credits == "standard"
    error_message = "Metadata and credits must be set."
  }

  assert {
    condition     = contains(data.aws_ami.this.owners, "444455556666") && length(data.aws_ssm_parameter.image) == 0
    error_message = "The image may come from the account that shares it."
  }

  assert {
    condition     = aws_instance.this["this"].placement_group == "shop-prod-web" && aws_instance.this["this"].tenancy == "dedicated" && aws_placement_group.this[0].strategy == "cluster"
    error_message = "The placement group must be used."
  }

  assert {
    condition     = aws_instance.this["this"].capacity_reservation_specification[0].capacity_reservation_target[0].capacity_reservation_id == "cr-0123456789abcdef0" && aws_ec2_capacity_reservation.this["0"].instance_count == 1 && aws_ec2_capacity_reservation.this["0"].instance_match_criteria == "targeted" && aws_ec2_capacity_reservation.this["0"].availability_zone == "us-east-1a" && aws_ec2_capacity_reservation.this["0"].placement_group_arn == "arn:aws:ec2:us-east-1:111122223333:placement-group/shop-prod-web"
    error_message = "The server must use its reservation, inside the placement group."
  }

  assert {
    condition     = jsonencode(aws_network_interface.this["this"].private_ips) == jsonencode(["10.0.1.10"]) && !aws_network_interface.this["this"].source_dest_check
    error_message = "The first card needs its address."
  }

  assert {
    condition     = aws_network_interface_attachment.extra["admin"].device_index == 1 && aws_network_interface.extra["admin"].tags["Name"] == "shop-prod-web-admin"
    error_message = "The second card must be attached."
  }

  assert {
    condition     = aws_eip.this[0].domain == "vpc" && aws_eip_association.this[0].network_interface_id == aws_network_interface.this["this"].id && output.public_ip == aws_eip.this[0].public_ip
    error_message = "The fixed address must sit on the network card."
  }

  assert {
    condition     = aws_ebs_volume.this["files"].availability_zone == "us-east-1a" && aws_ebs_volume.this["files"].encrypted && aws_ebs_volume.this["files"].kms_key_id == var.kms_key_arn && aws_ebs_volume.this["files"].final_snapshot && aws_ebs_volume.this["old"].snapshot_id == "snap-0123456789abcdef0" && aws_ebs_volume.this["old"].iops == 500
    error_message = "Data disks must be encrypted and keep a last snapshot."
  }

  assert {
    condition     = aws_volume_attachment.this["files"].device_name == "/dev/sdf" && aws_volume_attachment.this["files"].stop_instance_before_detaching
    error_message = "A data disk must be attached, and the server stopped before it is taken off."
  }

  assert {
    condition     = aws_lb_target_group_attachment.this["web"].target_id == aws_instance.this["this"].id
    error_message = "The server must be in the target group."
  }

  assert {
    condition     = aws_scheduler_schedule.this["stop"].target[0].arn == "arn:aws:scheduler:::aws-sdk:ec2:stopInstances" && aws_scheduler_schedule.this["start"].schedule_expression == "cron(0 7 ? * MON-FRI *)" && aws_scheduler_schedule.this["start"].schedule_expression_timezone == "Europe/Dublin" && jsondecode(aws_scheduler_schedule.this["stop"].target[0].input).InstanceIds[0] == "i-0123456789abcdef0"
    error_message = "The schedule must stop and start this server."
  }

  assert {
    condition     = jsonencode(keys(local.schedule_statements)) == jsonencode(["ReadSchedule", "StartAndStop", "UseDiskKey"]) && jsonencode(local.schedule_statements["StartAndStop"].resources) == jsonencode(["arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0"])
    error_message = "The schedule may reach only this server and the key."
  }

  assert {
    condition     = jsonencode(local.managed_policy_arns) == jsonencode(["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"])
    error_message = "Session Manager can be off, and other policies added."
  }

  assert {
    condition     = jsonencode(aws_backup_selection.this[0].resources) == jsonencode([aws_instance.this["this"].arn]) && aws_backup_selection.this[0].plan_id == "plan"
    error_message = "The server must be in the backup plan."
  }

  assert {
    condition     = jsonencode(keys(module.alarms.alarm_arns)) == jsonencode(["cpu", "disk_check", "status_check"]) && local.alarms["cpu"].threshold == 70 && local.alarms["cpu"].dimensions["InstanceId"] == "i-0123456789abcdef0"
    error_message = "A single server has three alarms with standard credits."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern) == { source = ["aws.ec2"], detail-type = ["EC2 Instance State-change Notification"], detail = { instance-id = ["i-0123456789abcdef0"], state = ["stopped", "terminated"] } }
    error_message = "Messages must be about this server only."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["quiet"].state == "DISABLED" && aws_cloudwatch_event_target.alert["ops"].arn == "arn:aws:sns:us-east-1:111122223333:ops"
    error_message = "A message can be paused."
  }

  assert {
    condition     = length(output.data_disk_ids) == 2
    error_message = "The disks must be in the outputs."
  }
}

run "disks_first" {
  state_key = "disks"
  command   = apply

  variables {
    data_disks = { files = { device_name = "/dev/sdf", size = 100 } }
  }
}

run "disks_cannot_move_zone" {
  state_key = "disks"
  command   = plan

  providers = {
    aws = aws.other_zone
  }

  variables {
    data_disks = { files = { device_name = "/dev/sdf", size = 100 } }
  }

  expect_failures = [terraform_data.disks]
}

run "disks_cannot_change_key" {
  state_key = "disks"
  command   = plan

  variables {
    data_disks  = { files = { device_name = "/dev/sdf", size = 100 } }
    kms_key_arn = null
    encryption  = "aws_key"
  }

  expect_failures = [terraform_data.disks]
}

run "aws_key_and_own_parts" {
  state_key = "own"
  command   = apply

  variables {
    encryption           = "aws_key"
    kms_key_arn          = null
    key_name             = ""
    role                 = { arn = "arn:aws:iam::111122223333:role/teams/web" }
    placement            = { group_name = "close" }
    data_disks           = { files = { device_name = "/dev/sdf", size = 125, type = "st1" } }
    capacity_reservation = { ids = ["cr-0aaaaaaaaaaaaaaaa"] }
    single               = { subnet_id = "subnet-0a1b2c3d4e5f60001", elastic_ip = { existing = { allocation_id = "eipalloc-0123456789abcdef0" } }, final_snapshots = false, schedule = { stop = "cron(0 19 ? * MON-FRI *)" } }
  }

  assert {
    condition     = local.key_name == null && aws_instance.this["this"].placement_group == "close" && aws_instance.this["this"].root_block_device[0].encrypted && length(data.aws_kms_key.this) == 0
    error_message = "An empty key name means no key, and the disk stays encrypted."
  }

  assert {
    condition     = length(module.role) == 0 && aws_iam_instance_profile.this.role == "web" && output.role_arn == "arn:aws:iam::111122223333:role/teams/web"
    error_message = "The own role must be used."
  }

  assert {
    condition     = length(aws_eip.this) == 0 && aws_eip_association.this[0].allocation_id == "eipalloc-0123456789abcdef0" && !aws_ebs_volume.this["files"].final_snapshot
    error_message = "The own address must be used."
  }

  assert {
    condition     = length(aws_scheduler_schedule.this) == 1 && jsonencode(keys(local.schedule_statements)) == jsonencode(["StartAndStop"])
    error_message = "Only the stop is planned, without rights on a key."
  }

  assert {
    condition     = length(aws_ec2_capacity_reservation.this) == 0 && aws_instance.this["this"].capacity_reservation_specification[0].capacity_reservation_target[0].capacity_reservation_id == "cr-0aaaaaaaaaaaaaaaa"
    error_message = "The own reservation must be used."
  }
}

run "group_defaults" {
  state_key = "group"
  command   = apply

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = length(aws_instance.this) == 0 && length(aws_network_interface.this) == 0 && length(aws_autoscaling_group.this) == 1
    error_message = "A group must make no single server."
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].min_size == 1 && aws_autoscaling_group.this["this"].max_size == 4 && aws_autoscaling_group.this["this"].health_check_type == "EC2" && aws_autoscaling_group.this["this"].default_instance_warmup == 120 && aws_autoscaling_group.this["this"].max_instance_lifetime == 0 && !aws_autoscaling_group.this["this"].protect_from_scale_in && !aws_autoscaling_group.this["this"].capacity_rebalance
    error_message = "The group must have its defaults."
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].launch_template[0].version == "7" && length(aws_autoscaling_group.this["this"].mixed_instances_policy) == 0
    error_message = "The group must use a numbered version of the template."
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].instance_refresh[0].preferences[0].auto_rollback && aws_autoscaling_group.this["this"].instance_refresh[0].preferences[0].min_healthy_percentage == 100 && aws_autoscaling_group.this["this"].instance_refresh[0].preferences[0].max_healthy_percentage == 110 && aws_autoscaling_group.this["this"].instance_maintenance_policy[0].max_healthy_percentage == 110
    error_message = "Updates must roll, start new servers first and go back when they fail."
  }

  assert {
    condition     = aws_launch_template.this["this"].metadata_options[0].http_tokens == "required" && aws_launch_template.this["this"].network_interfaces[0].associate_public_ip_address == "false" && aws_launch_template.this["this"].key_name == null && aws_launch_template.this["this"].image_id == "ami-0aaaaaaaaaaaaaaa1"
    error_message = "The template must be private and allow only IMDSv2."
  }

  assert {
    condition     = alltrue([for mapping in aws_launch_template.this["this"].block_device_mappings : mapping.ebs[0].encrypted == "true" && mapping.ebs[0].kms_key_id == var.kms_key_arn]) && length(aws_launch_template.this["this"].block_device_mappings) == 1
    error_message = "The disk must be encrypted."
  }

  assert {
    condition     = length(aws_launch_template.this["this"].tag_specifications) == 3
    error_message = "Servers, disks and network cards must have tags."
  }

  assert {
    condition     = aws_autoscaling_policy.cpu["this"].target_tracking_configuration[0].target_value == 60 && length(aws_autoscaling_policy.requests) + length(aws_autoscaling_policy.queue) + length(aws_autoscaling_policy.forecast) + length(aws_autoscaling_schedule.this) == 0
    error_message = "Only the CPU scales by default."
  }

  assert {
    condition     = output.id == "shop-prod-web" && output.launch_template_id == "lt-0123456789abcdef0" && output.private_ip == null
    error_message = "The outputs must name the group."
  }
}

run "group_follows_new_images" {
  state_key = "group"
  command   = apply

  providers = {
    aws = aws.new_image
  }

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = aws_launch_template.this["this"].image_id == "ami-0bbbbbbbbbbbbbbb2"
    error_message = "A group must take a newer image."
  }
}

run "group_with_everything" {
  state_key = "group_full"
  command   = apply

  variables {
    single               = null
    instance_type        = "m7g.large"
    user_data            = "#!/bin/bash\necho hello\n"
    target_group_arns    = { web = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/web/0123456789abcdef" }
    data_disks           = { cache = { device_name = "/dev/sdf", size = 50 } }
    spot                 = { percent = 70, on_demand_base = 1, max_price = "0.05" }
    capacity_reservation = { create = true, servers_per_subnet = 2, only = true }
    group = {
      subnet_ids           = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
      min_size             = 1
      max_size             = 8
      desired_size         = 3
      other_instance_types = ["m8g.large"]
      public_ips           = true
      max_age_days         = 30
      scale_in_protection  = true
      termination_policies = ["OldestInstance"]
      wait_for_capacity    = "0"
    }
    scaling = {
      cpu       = 40
      forecast  = "on"
      requests  = { per_server = 500, load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/web/0123456789abcdef", target_group = "web" }
      queue     = { name = "orders", messages_per_server = 20 }
      schedules = { night = { cron = "0 20 * * *", min_size = 0 } }
    }
    rolling_update = { min_healthy = 50, max_healthy = 120, auto_rollback = false, alarm_names = ["errors"], checkpoints = { percentages = [5, 20, 100], wait_seconds = 60 }, protected_servers = "Refresh" }
    lifecycle_hooks = {
      warm = { on = "launch", wait_seconds = 60, if_no_answer = "ABANDON", metadata = "x", notify = { target_arn = "arn:aws:sqs:us-east-1:111122223333:hooks", role_arn = "arn:aws:iam::111122223333:role/hooks" } }
      logs = { on = "terminate", wait_seconds = 300, if_no_answer = "CONTINUE" }
    }
    alarms = { create = true, disabled = ["disk_check"] }
    alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" }, all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", events = ["launched", "update_started"] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].health_check_type == "ELB" && aws_autoscaling_group.this["this"].desired_capacity == 3 && aws_autoscaling_group.this["this"].max_instance_lifetime == 2592000 && aws_autoscaling_group.this["this"].protect_from_scale_in && jsonencode(aws_autoscaling_group.this["this"].termination_policies) == jsonencode(["OldestInstance"]) && aws_autoscaling_group.this["this"].placement_group == null && aws_autoscaling_group.this["this"].capacity_rebalance
    error_message = "The group settings must reach the group."
  }

  assert {
    condition     = one(aws_autoscaling_group.this["this"].traffic_source[*].identifier) == "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/web/0123456789abcdef" && one(aws_autoscaling_group.this["this"].traffic_source[*].type) == "elbv2"
    error_message = "The group must send its servers to the target group."
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].mixed_instances_policy[0].instances_distribution[0].on_demand_percentage_above_base_capacity == 30 && aws_autoscaling_group.this["this"].mixed_instances_policy[0].instances_distribution[0].on_demand_base_capacity == 1 && aws_autoscaling_group.this["this"].mixed_instances_policy[0].instances_distribution[0].spot_allocation_strategy == "price-capacity-optimized" && aws_autoscaling_group.this["this"].mixed_instances_policy[0].instances_distribution[0].spot_max_price == "0.05"
    error_message = "Spot must be 70 percent above one normal server."
  }

  assert {
    condition     = jsonencode(aws_autoscaling_group.this["this"].mixed_instances_policy[0].launch_template[0].override[*].instance_type) == jsonencode(["m7g.large", "m8g.large"]) && length(aws_autoscaling_group.this["this"].launch_template) == 0
    error_message = "Both types must be offered in order."
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].capacity_reservation_specification[0].capacity_reservation_preference == "capacity-reservations-only" && length(aws_autoscaling_group.this["this"].capacity_reservation_specification[0].capacity_reservation_target[0].capacity_reservation_ids) == 2 && aws_ec2_capacity_reservation.this["1"].instance_count == 2 && aws_ec2_capacity_reservation.this["1"].availability_zone == "us-east-1b" && aws_ec2_capacity_reservation.this["1"].placement_group_arn == null
    error_message = "Each subnet needs its reservation."
  }

  assert {
    condition     = !aws_autoscaling_group.this["this"].instance_refresh[0].preferences[0].auto_rollback && jsonencode(aws_autoscaling_group.this["this"].instance_refresh[0].preferences[0].checkpoint_percentages) == jsonencode([5, 20, 100]) && aws_autoscaling_group.this["this"].instance_refresh[0].preferences[0].checkpoint_delay == "60" && jsonencode(aws_autoscaling_group.this["this"].instance_refresh[0].preferences[0].alarm_specification[0].alarms) == jsonencode(["errors"]) && aws_autoscaling_group.this["this"].instance_refresh[0].preferences[0].scale_in_protected_instances == "Refresh"
    error_message = "The update must stop at its checkpoints."
  }

  assert {
    condition     = length(aws_autoscaling_group.this["this"].initial_lifecycle_hook) == 2 && aws_autoscaling_lifecycle_hook.this["warm"].lifecycle_transition == "autoscaling:EC2_INSTANCE_LAUNCHING" && aws_autoscaling_lifecycle_hook.this["warm"].default_result == "ABANDON" && aws_autoscaling_lifecycle_hook.this["warm"].notification_target_arn == "arn:aws:sqs:us-east-1:111122223333:hooks" && aws_autoscaling_lifecycle_hook.this["logs"].lifecycle_transition == "autoscaling:EC2_INSTANCE_TERMINATING" && aws_autoscaling_lifecycle_hook.this["logs"].heartbeat_timeout == 300
    error_message = "Hooks must also cover the first servers."
  }

  assert {
    condition     = aws_autoscaling_policy.requests[0].target_tracking_configuration[0].predefined_metric_specification[0].resource_label == "app/web/0123456789abcdef/targetgroup/web/0123456789abcdef"
    error_message = "The label must name the load balancer and the target group."
  }

  assert {
    condition     = one([for metric in aws_autoscaling_policy.queue[0].target_tracking_configuration[0].customized_metric_specification[0].metrics : metric.expression if metric.return_data]) == "IF(servers > 0, messages / servers, messages)"
    error_message = "The queue must count for each server, also with none."
  }

  assert {
    condition     = aws_autoscaling_policy.forecast[0].predictive_scaling_configuration[0].mode == "ForecastAndScale" && tonumber(aws_autoscaling_policy.forecast[0].predictive_scaling_configuration[0].metric_specification[0].target_value) == 40
    error_message = "The forecast must scale."
  }

  assert {
    condition     = aws_autoscaling_schedule.this["night"].min_size == 0 && aws_autoscaling_schedule.this["night"].max_size == -1 && aws_autoscaling_schedule.this["night"].desired_capacity == -1
    error_message = "A schedule must change only what it names."
  }

  assert {
    condition     = aws_launch_template.this["this"].user_data == base64encode(var.user_data) && aws_launch_template.this["this"].network_interfaces[0].associate_public_ip_address == "true" && length(aws_launch_template.this["this"].block_device_mappings) == 2 && length(aws_ebs_volume.this) == 0
    error_message = "The template must hold the script and the disks."
  }

  assert {
    condition     = jsonencode(keys(module.alarms.alarm_arns)) == jsonencode(["cpu", "max_size_reached", "servers_low", "status_check"]) && local.alarms["servers_low"].threshold == 1 && local.alarms["max_size_reached"].threshold == 8 && local.alarms["cpu"].dimensions["AutoScalingGroupName"] == "shop-prod-web"
    error_message = "A group has its own alarms."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern).detail-type == ["EC2 Instance Launch Unsuccessful", "EC2 Instance Terminate Unsuccessful", "EC2 Auto Scaling Instance Refresh Failed", "EC2 Auto Scaling Instance Refresh Rollback Failed", "EC2 Auto Scaling Instance Refresh Rollback Succeeded"] && jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern).detail.AutoScalingGroupName == ["shop-prod-web"]
    error_message = "Failures of this group must send a message."
  }
}

run "group_with_warm_pool" {
  state_key = "warm"
  command   = apply

  variables {
    single               = null
    group                = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], one_zone = true, min_size = 0, max_size = 1 }
    scaling              = { cpu = 0 }
    rolling_update       = { enabled = false }
    warm_pool            = { min_size = 1, max_prepared = 2, reuse = true }
    placement            = { strategy = "cluster" }
    capacity_reservation = { resource_group_arn = "arn:aws:resource-groups:us-east-1:111122223333:group/reserved" }
    alarms               = { create = true }
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].warm_pool[0].pool_state == "Stopped" && aws_autoscaling_group.this["this"].warm_pool[0].min_size == 1 && aws_autoscaling_group.this["this"].warm_pool[0].max_group_prepared_capacity == 2 && aws_autoscaling_group.this["this"].warm_pool[0].instance_reuse_policy[0].reuse_on_scale_in
    error_message = "The warm pool must be set."
  }

  assert {
    condition     = length(aws_autoscaling_group.this["this"].instance_refresh) == 0 && length(aws_autoscaling_policy.cpu) == 0
    error_message = "Updates and scaling can be off."
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].capacity_reservation_specification[0].capacity_reservation_preference == "capacity-reservations-first" && jsonencode(aws_autoscaling_group.this["this"].capacity_reservation_specification[0].capacity_reservation_target[0].capacity_reservation_resource_group_arns) == jsonencode(["arn:aws:resource-groups:us-east-1:111122223333:group/reserved"])
    error_message = "A group of reservations can be used."
  }

  assert {
    condition     = !contains(keys(local.alarms), "servers_low") && contains(keys(local.alarms), "surplus_credits")
    error_message = "A group that may be empty has no alarm for too few servers."
  }
}

run "hook_first" {
  state_key = "hooks"
  command   = apply

  variables {
    single          = null
    group           = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    lifecycle_hooks = { logs = { on = "terminate", wait_seconds = 60, if_no_answer = "CONTINUE" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = one(aws_autoscaling_group.this["this"].initial_lifecycle_hook[*].heartbeat_timeout) == 60 && aws_autoscaling_lifecycle_hook.this["logs"].heartbeat_timeout == 60
    error_message = "The first servers must have the hook."
  }
}

run "hook_change_keeps_the_group" {
  state_key = "hooks"
  command   = apply

  variables {
    single          = null
    group           = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    lifecycle_hooks = { logs = { on = "terminate", wait_seconds = 600, if_no_answer = "CONTINUE" }, warm = { on = "launch", wait_seconds = 90, if_no_answer = "CONTINUE" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = one(aws_autoscaling_group.this["this"].initial_lifecycle_hook[*].heartbeat_timeout) == 60 && aws_autoscaling_lifecycle_hook.this["logs"].heartbeat_timeout == 600 && aws_autoscaling_lifecycle_hook.this["warm"].heartbeat_timeout == 90
    error_message = "A changed hook must not change the group, because AWS would make it again with all its servers."
  }
}

run "partition_group" {
  state_key = "partition"
  command   = apply

  variables {
    placement = { strategy = "partition", partitions = 3 }
  }

  assert {
    condition     = aws_placement_group.this[0].strategy == "partition" && aws_placement_group.this[0].partition_count == 3 && aws_instance.this["this"].placement_group == "shop-prod-web"
    error_message = "The partitions must reach the placement group."
  }
}

run "fast_disks" {
  state_key = "fast"
  command   = plan

  variables {
    root_disk  = { size = 16, iops = 8000, throughput = 2000 }
    data_disks = { small = { device_name = "/dev/sdf", size = 1, iops = 3000 }, fast = { device_name = "/dev/sdg", size = 10, type = "io2", iops = 10000 } }
  }

  assert {
    condition     = aws_instance.this["this"].root_block_device[0].throughput == 2000 && aws_ebs_volume.this["small"].iops == 3000 && aws_ebs_volume.this["fast"].iops == 10000
    error_message = "The fastest disks of AWS must be possible."
  }
}

run "single_with_processor_and_network" {
  state_key = "processor"
  command   = apply

  variables {
    instance_type       = "m8g.xlarge"
    cpu_options         = { cores = 2, threads_per_core = 1, nested_virtualization = true, sev_snp = false }
    nitro_enclaves      = true
    ipv6                = { addresses = 2, primary = true }
    connection_tracking = { tcp_established = 3600, udp_stream = 120, udp = 60 }
    metadata            = { ipv6 = true }
    placement           = { strategy = "partition", partitions = 3, partition_number = 3 }
    data_disks          = { old = { device_name = "/dev/sdf", snapshot_id = "snap-0123456789abcdef0", initialization_rate = 300 } }
    single              = { subnet_id = "subnet-0a1b2c3d4e5f60001", elastic_ip = { ipam_pool_id = "ipam-pool-0123456789abcdef0" }, stop_protection = true, schedule = { start = "cron(0 7 ? * MON-FRI *)" } }
  }

  override_data {
    target = data.aws_ec2_instance_type.this
    values = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"], valid_cores = [1, 2, 4], valid_threads_per_core = [1, 2], supported_cpu_features = ["nested-virtualization"], nitro_enclaves_support = "supported", bandwidth_weightings = ["default", "vpc-1", "ebs-1"] }
  }

  assert {
    condition     = aws_instance.this["this"].cpu_options[0].core_count == 2 && aws_instance.this["this"].cpu_options[0].threads_per_core == 1 && aws_instance.this["this"].cpu_options[0].nested_virtualization == "enabled" && aws_instance.this["this"].cpu_options[0].amd_sev_snp == "disabled"
    error_message = "The processor settings must reach the server."
  }

  assert {
    condition     = aws_instance.this["this"].enclave_options[0].enabled && aws_instance.this["this"].disable_api_stop && aws_instance.this["this"].placement_partition_number == 3 && aws_instance.this["this"].metadata_options[0].http_protocol_ipv6 == "enabled" && aws_instance.this["this"].metadata_options[0].http_tokens == "required"
    error_message = "Enclaves, the stop protection, the partition and the metadata address must be set."
  }

  assert {
    condition     = aws_network_interface.this["this"].ipv6_address_count == 2 && aws_network_interface.this["this"].enable_primary_ipv6
    error_message = "The first card must have its IPv6 addresses."
  }

  assert {
    condition     = aws_network_interface.this["this"].connection_tracking_specification[0].tcp_established_timeout == 3600 && aws_network_interface.this["this"].connection_tracking_specification[0].udp_stream_timeout == 120 && aws_network_interface.this["this"].connection_tracking_specification[0].udp_timeout == 60
    error_message = "The first card must forget quiet connections earlier."
  }

  assert {
    condition     = aws_ebs_volume.this["old"].volume_initialization_rate == 300 && aws_eip.this[0].ipam_pool_id == "ipam-pool-0123456789abcdef0"
    error_message = "The disk must load at its speed, and the address come from the pool."
  }
}

run "single_without_processor_and_network" {
  state_key = "processor"
  command   = apply

  variables {
    instance_type = "m8g.xlarge"
    metadata      = { ipv6 = false }
  }

  assert {
    condition     = !aws_instance.this["this"].enclave_options[0].enabled && !aws_instance.this["this"].disable_api_stop && aws_instance.this["this"].metadata_options[0].http_protocol_ipv6 == "disabled"
    error_message = "Taking the settings away must turn them off."
  }

  assert {
    condition     = length(aws_eip.this) == 0 && length(aws_ebs_volume.this) == 0 && length(aws_placement_group.this) == 0
    error_message = "Nothing extra may stay."
  }
}

run "group_with_processor_and_network" {
  state_key = "group_processor"
  command   = apply

  variables {
    single              = null
    instance_type       = "m8g.xlarge"
    cpu_options         = { nested_virtualization = true }
    nitro_enclaves      = true
    ipv6                = { addresses = 1, primary = true }
    connection_tracking = { tcp_established = 600 }
    metadata            = { ipv6 = false }
    data_disks          = { old = { device_name = "/dev/sdf", snapshot_id = "snap-0123456789abcdef0", initialization_rate = 100 } }
    lifecycle_hooks     = { logs = { on = "terminate", wait_seconds = 60, if_no_answer = "ABANDON" } }
    rolling_update      = { standby_servers = "Wait" }
    group = {
      subnet_ids          = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
      bandwidth_weighting = "ebs-1"
      license_arns        = ["arn:aws:license-manager:us-east-1:111122223333:license-configuration:lic-0123456789abcdef0123456789abcdef"]
      suspended_processes = ["AZRebalance"]
      on_abandoned_hook   = "retain"
    }
    scaling = {
      scale_in              = false
      forecast              = "watch"
      forecast_lead_seconds = 600
      queue                 = { name = "orders", messages_per_server = 20 }
      metrics = {
        memory = { target = 70, namespace = "CWAgent", name = "mem_used_percent" }
        jobs   = { target = 5, namespace = "Shop", name = "Jobs", statistic = "Maximum", dimensions = { Queue = "print" }, unit = "Count", period = 10 }
      }
    }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  override_data {
    target = data.aws_ec2_instance_type.this
    values = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"], valid_cores = [1, 2, 4], valid_threads_per_core = [1, 2], supported_cpu_features = ["nested-virtualization"], nitro_enclaves_support = "supported", bandwidth_weightings = ["default", "vpc-1", "ebs-1"] }
  }

  assert {
    condition     = aws_launch_template.this["this"].cpu_options[0].nested_virtualization == "enabled" && aws_launch_template.this["this"].cpu_options[0].amd_sev_snp == null && aws_launch_template.this["this"].enclave_options[0].enabled && aws_launch_template.this["this"].network_performance_options[0].bandwidth_weighting == "ebs-1" && one(aws_launch_template.this["this"].license_specification[*].license_configuration_arn) == var.group.license_arns[0]
    error_message = "The template must hold the processor, enclaves, bandwidth and license."
  }

  assert {
    condition     = aws_launch_template.this["this"].network_interfaces[0].ipv6_address_count == 1 && aws_launch_template.this["this"].network_interfaces[0].primary_ipv6 == "true" && aws_launch_template.this["this"].network_interfaces[0].connection_tracking_specification[0].tcp_established_timeout == 600 && aws_launch_template.this["this"].metadata_options[0].http_protocol_ipv6 == "disabled"
    error_message = "The template must hold the network settings."
  }

  assert {
    condition     = one([for mapping in aws_launch_template.this["this"].block_device_mappings : mapping.ebs[0].volume_initialization_rate if mapping.device_name == "/dev/sdf"]) == 100
    error_message = "The disk must load at its speed."
  }

  assert {
    condition     = jsonencode(aws_autoscaling_group.this["this"].suspended_processes) == jsonencode(["AZRebalance"]) && aws_autoscaling_group.this["this"].instance_lifecycle_policy[0].retention_triggers[0].terminate_hook_abandon == "retain" && aws_autoscaling_group.this["this"].instance_refresh[0].preferences[0].standby_instances == "Wait"
    error_message = "The settings must reach the group."
  }

  assert {
    condition     = aws_autoscaling_policy.cpu["this"].target_tracking_configuration[0].disable_scale_in && aws_autoscaling_policy.queue[0].target_tracking_configuration[0].disable_scale_in && aws_autoscaling_policy.metric["memory"].target_tracking_configuration[0].disable_scale_in
    error_message = "No target may take servers away."
  }

  assert {
    condition     = aws_autoscaling_policy.metric["memory"].name == "metric-memory" && aws_autoscaling_policy.metric["memory"].target_tracking_configuration[0].target_value == 70 && one(aws_autoscaling_policy.metric["memory"].target_tracking_configuration[0].customized_metric_specification[0].metric_dimension[*].value) == "shop-prod-web" && aws_autoscaling_policy.metric["memory"].target_tracking_configuration[0].customized_metric_specification[0].statistic == "Average"
    error_message = "A metric without dimensions must be about this group."
  }

  assert {
    condition     = alltrue([for metric in aws_autoscaling_policy.metric["jobs"].target_tracking_configuration[0].customized_metric_specification : metric.namespace == "Shop" && metric.metric_name == "Jobs" && metric.statistic == "Maximum" && metric.unit == "Count" && metric.period == 10 && one(metric.metric_dimension[*].name) == "Queue"])
    error_message = "Every field of a metric must reach its policy."
  }

  assert {
    condition     = aws_autoscaling_policy.forecast[0].predictive_scaling_configuration[0].scheduling_buffer_time == "600"
    error_message = "The forecast must start servers earlier."
  }
}

run "group_without_processor_and_network" {
  state_key = "group_processor"
  command   = apply

  variables {
    single        = null
    instance_type = "m8g.xlarge"
    group         = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], on_abandoned_hook = "terminate" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = length(aws_launch_template.this["this"].cpu_options) == 0 && length(aws_launch_template.this["this"].enclave_options) == 0 && length(aws_launch_template.this["this"].network_performance_options) == 0 && length(aws_launch_template.this["this"].license_specification) == 0 && length(aws_launch_template.this["this"].network_interfaces[0].connection_tracking_specification) == 0 && aws_launch_template.this["this"].network_interfaces[0].primary_ipv6 == null
    error_message = "Without the inputs the template must stay as it was."
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].suspended_processes == null && aws_autoscaling_group.this["this"].instance_lifecycle_policy[0].retention_triggers[0].terminate_hook_abandon == "terminate" && aws_autoscaling_group.this["this"].instance_refresh[0].preferences[0].standby_instances == "Ignore" && length(aws_autoscaling_policy.metric) == 0 && !aws_autoscaling_policy.cpu["this"].target_tracking_configuration[0].disable_scale_in
    error_message = "The group must go back to its defaults."
  }
}

run "long_name_is_shortened" {
  state_key = "long"
  command   = apply

  variables {
    name   = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
    alerts = { operations-team-a1 = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" } }
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert["operations-team-a1"].name) <= 64 && length(aws_iam_instance_profile.this.name) <= 128
    error_message = "Long names must fit."
  }
}

run "refuses_bad_application" {
  state_key = "refuse"
  command   = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "refuses_bad_environment" {
  state_key = "refuse"
  command   = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "refuses_bad_name" {
  state_key = "refuse"
  command   = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "refuses_long_name" {
  state_key = "refuse"
  command   = plan

  variables {
    name = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
  }

  expect_failures = [var.name]
}

run "refuses_too_many_tags" {
  state_key = "refuse"
  command   = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "refuses_reserved_tags" {
  state_key = "refuse"
  command   = plan

  variables {
    tags = { "aws:x" = "y" }
  }

  expect_failures = [var.tags]
}

run "refuses_both_kinds" {
  state_key = "refuse"
  command   = plan

  variables {
    group = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], one_zone = true }
  }

  expect_failures = [var.single]
}

run "refuses_neither_kind" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
  }

  expect_failures = [var.single]
}

run "refuses_bad_subnet" {
  state_key = "refuse"
  command   = plan

  variables {
    single = { subnet_id = "x" }
  }

  expect_failures = [var.single]
}

run "refuses_bad_private_ip" {
  state_key = "refuse"
  command   = plan

  variables {
    single = { subnet_id = "subnet-0a1b2c3d4e5f60001", private_ip = "x" }
  }

  expect_failures = [var.single]
}

run "refuses_bad_elastic_ip" {
  state_key = "refuse"
  command   = plan

  variables {
    single = { subnet_id = "subnet-0a1b2c3d4e5f60001", elastic_ip = { existing = { allocation_id = "x" } } }
  }

  expect_failures = [var.single]
}

run "refuses_card_with_index_zero" {
  state_key = "refuse"
  command   = plan

  variables {
    single = { subnet_id = "subnet-0a1b2c3d4e5f60001", network_cards = { a = { index = 0, subnet_id = "subnet-0a1b2c3d4e5f60002", security_group_ids = ["sg-0a1b2c3d4e5f60001"] } } }
  }

  expect_failures = [var.single]
}

run "refuses_cards_with_same_index" {
  state_key = "refuse"
  command   = plan

  variables {
    single = { subnet_id = "subnet-0a1b2c3d4e5f60001", network_cards = { a = { index = 1, subnet_id = "subnet-0a1b2c3d4e5f60002", security_group_ids = ["sg-0a1b2c3d4e5f60001"] }, b = { index = 1, subnet_id = "subnet-0a1b2c3d4e5f60002", security_group_ids = ["sg-0a1b2c3d4e5f60001"] } } }
  }

  expect_failures = [var.single]
}

run "refuses_empty_schedule" {
  state_key = "refuse"
  command   = plan

  variables {
    single = { subnet_id = "subnet-0a1b2c3d4e5f60001", schedule = {} }
  }

  expect_failures = [var.single]
}

run "refuses_bad_schedule" {
  state_key = "refuse"
  command   = plan

  variables {
    single = { subnet_id = "subnet-0a1b2c3d4e5f60001", schedule = { stop = "0 19 * * *" } }
  }

  expect_failures = [var.single]
}

run "refuses_one_subnet" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [var.group]
}

run "more_servers" {
  command = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], min_size = 3 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = aws_autoscaling_group.this["this"].min_size == 3 && aws_autoscaling_group.this["this"].max_size == 4
    error_message = "More servers when asked for."
  }
}

run "refuses_min_above_max" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], min_size = 5 }
  }

  expect_failures = [var.group]
}

run "refuses_desired_above_max" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], desired_size = 9 }
  }

  expect_failures = [var.group]
}

run "refuses_same_type_twice" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], other_instance_types = ["t4g.small"] }
  }

  expect_failures = [var.group]
}

run "refuses_bad_warmup" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], warmup_seconds = 4000 }
  }

  expect_failures = [var.group]
}

run "refuses_bad_age" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], max_age_days = 400 }
  }

  expect_failures = [var.group]
}

run "refuses_bad_termination_policy" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], termination_policies = ["x"] }
  }

  expect_failures = [var.group]
}

run "refuses_bad_wait" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], wait_for_capacity = "x" }
  }

  expect_failures = [var.group]
}

run "refuses_subnets_in_one_zone" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
  }

  expect_failures = [aws_autoscaling_group.this]
}

run "refuses_bad_type" {
  state_key = "refuse"
  command   = plan

  variables {
    instance_type = "x"
  }

  expect_failures = [var.instance_type]
}

run "refuses_two_images" {
  state_key = "refuse"
  command   = plan

  variables {
    image = { id = "ami-0ccccccccccccccc3", ssm_parameter_name = "/a/b" }
  }

  expect_failures = [var.image]
}

run "refuses_bad_image" {
  state_key = "refuse"
  command   = plan

  variables {
    image = { id = "x" }
  }

  expect_failures = [var.image]
}

run "refuses_bad_parameter" {
  state_key = "refuse"
  command   = plan

  variables {
    image = { ssm_parameter_name = "x" }
  }

  expect_failures = [var.image]
}

run "refuses_bad_owner" {
  state_key = "refuse"
  command   = plan

  variables {
    image = { owner_id = "x" }
  }

  expect_failures = [var.image]
}

run "refuses_long_user_data" {
  state_key = "refuse"
  command   = plan

  variables {
    user_data = join("", [for index in range(1000) : "twenty letters here!"])
  }

  expect_failures = [var.user_data]
}

run "refuses_long_key_name" {
  state_key = "refuse"
  command   = plan

  variables {
    key_name = join("", [for index in range(256) : "x"])
  }

  expect_failures = [var.key_name]
}

run "refuses_no_security_group" {
  state_key = "refuse"
  command   = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "refuses_bad_target_group" {
  state_key = "refuse"
  command   = plan

  variables {
    target_group_arns = { a = "x" }
  }

  expect_failures = [var.target_group_arns]
}

run "refuses_bad_role" {
  state_key = "refuse"
  command   = plan

  variables {
    role = { arn = "x" }
  }

  expect_failures = [var.role]
}

run "refuses_policies_with_own_role" {
  state_key = "refuse"
  command   = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/web" }
    managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
  }

  expect_failures = [var.role]
}

run "refuses_bad_policy" {
  state_key = "refuse"
  command   = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "refuses_reserved_policy_name" {
  state_key = "refuse"
  command   = plan

  variables {
    inline_policies = { schedule = "{}" }
  }

  expect_failures = [var.inline_policies]
}

run "refuses_bad_boundary" {
  state_key = "refuse"
  command   = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "refuses_no_encryption" {
  state_key = "refuse"
  command   = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "refuses_key_alias" {
  state_key = "refuse"
  command   = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_missing_key" {
  state_key = "refuse"
  command   = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_old_root_type" {
  state_key = "refuse"
  command   = plan

  variables {
    root_disk = { type = "gp2" }
  }

  expect_failures = [var.root_disk]
}

run "refuses_io2_root_without_iops" {
  state_key = "refuse"
  command   = plan

  variables {
    root_disk = { type = "io2" }
  }

  expect_failures = [var.root_disk]
}

run "refuses_slow_gp3" {
  state_key = "refuse"
  command   = plan

  variables {
    root_disk = { iops = 100 }
  }

  expect_failures = [var.root_disk]
}

run "refuses_throughput_above_a_quarter_of_iops" {
  state_key = "refuse"
  command   = plan

  variables {
    root_disk = { throughput = 1000 }
  }

  expect_failures = [var.root_disk]
}

run "refuses_too_many_iops_for_the_size" {
  state_key = "refuse"
  command   = plan

  variables {
    root_disk = { size = 10, iops = 6000 }
  }

  expect_failures = [var.root_disk]
}

run "refuses_disk_named_root" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { root = { device_name = "/dev/sdf", size = 5 } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_old_disk_type" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", size = 5, type = "gp2" } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_disk_without_size" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", type = "gp3" } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_small_st1" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", size = 5, type = "st1" } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_iops_on_st1" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", size = 200, type = "st1", iops = 500 } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_throughput_on_io2" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", size = 5, type = "io2", iops = 500, throughput = 200 } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_throughput_of_data_disk_above_a_quarter_of_iops" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", size = 100, iops = 4000, throughput = 1001 } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_io2_with_too_many_iops_for_the_size" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", size = 4, type = "io2", iops = 5000 } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_same_device_twice" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", size = 5 }, b = { device_name = "/dev/sdf", size = 5 } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_bad_snapshot" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", snapshot_id = "x" } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_bad_hop_limit" {
  state_key = "refuse"
  command   = plan

  variables {
    metadata = { hop_limit = 0 }
  }

  expect_failures = [var.metadata]
}

run "refuses_metadata_tags_with_a_space" {
  state_key = "refuse"
  command   = plan

  variables {
    tags     = { "Cost Center" = "1" }
    metadata = { tags = true }
  }

  expect_failures = [var.metadata]
}

run "refuses_metadata_tags_with_a_slash" {
  state_key = "refuse"
  command   = plan

  variables {
    tags     = { "team/name" = "web" }
    metadata = { tags = true }
  }

  expect_failures = [var.metadata]
}

run "refuses_credits_on_other_types" {
  state_key = "refuse"
  command   = plan

  variables {
    instance_type = "m7g.large"
    cpu_credits   = "standard"
  }

  expect_failures = [var.cpu_credits]
}

run "refuses_strategy_and_group_name" {
  state_key = "refuse"
  command   = plan

  variables {
    placement = { strategy = "spread", group_name = "a" }
  }

  expect_failures = [var.placement]
}

run "refuses_partitions_without_strategy" {
  state_key = "refuse"
  command   = plan

  variables {
    placement = { partitions = 3 }
  }

  expect_failures = [var.placement]
}

run "refuses_host_tenancy" {
  state_key = "refuse"
  command   = plan

  variables {
    placement = { tenancy = "host" }
  }

  expect_failures = [var.placement]
}

run "refuses_dedicated_with_spread" {
  state_key = "refuse"
  command   = plan

  variables {
    placement = { strategy = "spread", tenancy = "dedicated" }
  }

  expect_failures = [var.placement]
}

run "refuses_dedicated_with_three_partitions" {
  state_key = "refuse"
  command   = plan

  variables {
    placement = { strategy = "partition", partitions = 3, tenancy = "dedicated" }
  }

  expect_failures = [var.placement]
}

run "refuses_cluster_over_zones" {
  state_key = "refuse"
  command   = plan

  variables {
    single    = null
    group     = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    placement = { strategy = "cluster" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.placement]
}

run "refuses_empty_reservation" {
  state_key = "refuse"
  command   = plan

  variables {
    capacity_reservation = {}
  }

  expect_failures = [var.capacity_reservation]
}

run "refuses_reservation_with_spread" {
  state_key = "refuse"
  command   = plan

  variables {
    placement            = { strategy = "spread" }
    capacity_reservation = { create = true }
  }

  expect_failures = [var.capacity_reservation]
}

run "refuses_reservation_with_partition" {
  state_key = "refuse"
  command   = plan

  variables {
    placement            = { strategy = "partition" }
    capacity_reservation = { create = true }
  }

  expect_failures = [var.capacity_reservation]
}

run "refuses_two_reservations_for_one" {
  state_key = "refuse"
  command   = plan

  variables {
    capacity_reservation = { ids = ["cr-0aaaaaaaaaaaaaaaa", "cr-0bbbbbbbbbbbbbbbb"] }
  }

  expect_failures = [var.capacity_reservation]
}

run "refuses_only_for_single" {
  state_key = "refuse"
  command   = plan

  variables {
    capacity_reservation = { create = true, only = true }
  }

  expect_failures = [var.capacity_reservation]
}

run "refuses_scaling_for_single" {
  state_key = "refuse"
  command   = plan

  variables {
    scaling = { cpu = 50 }
  }

  expect_failures = [var.scaling]
}

run "refuses_bad_cpu" {
  state_key = "refuse"
  command   = plan

  variables {
    single  = null
    group   = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    scaling = { cpu = 101 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.scaling]
}

run "refuses_requests_without_target_group" {
  state_key = "refuse"
  command   = plan

  variables {
    single  = null
    group   = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    scaling = { requests = { per_server = 5, load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/web/0123456789abcdef", target_group = "x" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.scaling]
}

run "refuses_queue_arn" {
  state_key = "refuse"
  command   = plan

  variables {
    single  = null
    group   = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    scaling = { queue = { name = "arn:aws:sqs:us-east-1:111122223333:a", messages_per_server = 5 } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.scaling]
}

run "refuses_forecast_without_cpu" {
  state_key = "refuse"
  command   = plan

  variables {
    single  = null
    group   = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    scaling = { cpu = 0, forecast = "on" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.scaling]
}

run "refuses_schedule_without_size" {
  state_key = "refuse"
  command   = plan

  variables {
    single  = null
    group   = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    scaling = { schedules = { a = { cron = "0 1 * * *" } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.scaling]
}

run "refuses_spot_for_single" {
  state_key = "refuse"
  command   = plan

  variables {
    spot = { percent = 50 }
  }

  expect_failures = [var.spot]
}

run "refuses_bad_spot" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    spot   = { percent = 0 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.spot]
}

run "refuses_bad_spot_price" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    spot   = { percent = 5, max_price = "x" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.spot]
}

run "refuses_rolling_update_for_single" {
  state_key = "refuse"
  command   = plan

  variables {
    rolling_update = { max_healthy = 150 }
  }

  expect_failures = [var.rolling_update]
}

run "refuses_update_that_cannot_move" {
  state_key = "refuse"
  command   = plan

  variables {
    single         = null
    group          = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    rolling_update = { min_healthy = 100, max_healthy = 100 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.rolling_update]
}

run "refuses_bad_checkpoints" {
  state_key = "refuse"
  command   = plan

  variables {
    single         = null
    group          = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    rolling_update = { checkpoints = { percentages = [50, 20, 100] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.rolling_update]
}

run "refuses_checkpoints_without_end" {
  state_key = "refuse"
  command   = plan

  variables {
    single         = null
    group          = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    rolling_update = { checkpoints = { percentages = [50] } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.rolling_update]
}

run "refuses_bad_protected_servers" {
  state_key = "refuse"
  command   = plan

  variables {
    single         = null
    group          = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    rolling_update = { protected_servers = "x" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.rolling_update]
}

run "refuses_hook_for_single" {
  state_key = "refuse"
  command   = plan

  variables {
    lifecycle_hooks = { a = { on = "launch", wait_seconds = 60, if_no_answer = "CONTINUE" } }
  }

  expect_failures = [var.lifecycle_hooks]
}

run "refuses_bad_hook" {
  state_key = "refuse"
  command   = plan

  variables {
    single          = null
    group           = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    lifecycle_hooks = { a = { on = "x", wait_seconds = 60, if_no_answer = "CONTINUE" } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.lifecycle_hooks]
}

run "refuses_bad_hook_target" {
  state_key = "refuse"
  command   = plan

  variables {
    single          = null
    group           = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    lifecycle_hooks = { a = { on = "launch", wait_seconds = 60, if_no_answer = "CONTINUE", notify = { target_arn = "x", role_arn = "x" } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.lifecycle_hooks]
}

run "refuses_warm_pool_for_single" {
  state_key = "refuse"
  command   = plan

  variables {
    warm_pool = {}
  }

  expect_failures = [var.warm_pool]
}

run "refuses_bad_warm_pool" {
  state_key = "refuse"
  command   = plan

  variables {
    single    = null
    group     = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    warm_pool = { state = "x" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.warm_pool]
}

run "refuses_warm_pool_with_spot" {
  state_key = "refuse"
  command   = plan

  variables {
    single    = null
    group     = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    warm_pool = {}
    spot      = { percent = 50 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.warm_pool]
}

run "refuses_backup_for_group" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    backup = { plan_id = "a", role_arn = "arn:aws:iam::111122223333:role/a" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.backup]
}

run "refuses_bad_backup" {
  state_key = "refuse"
  command   = plan

  variables {
    backup = { plan_id = "", role_arn = "x" }
  }

  expect_failures = [var.backup]
}

run "refuses_bad_alarm_topic" {
  state_key = "refuse"
  command   = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "refuses_unknown_alarm" {
  state_key = "refuse"
  command   = plan

  variables {
    alarms = { disabled = ["servers_low"] }
  }

  expect_failures = [var.alarms]
}

run "refuses_zero_threshold" {
  state_key = "refuse"
  command   = plan

  variables {
    alarms = { thresholds = { cpu = 0 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_bad_alert_label" {
  state_key = "refuse"
  command   = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops" } }
  }

  expect_failures = [var.alerts]
}

run "refuses_fifo_alert_topic" {
  state_key = "refuse"
  command   = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "refuses_unknown_event" {
  state_key = "refuse"
  command   = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops", events = ["launched"] } }
  }

  expect_failures = [var.alerts]
}

run "refuses_type_that_does_not_fit_the_image" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.intel_only
  }

  expect_failures = [data.aws_ec2_instance_type.this]
}

run "refuses_type_without_spot" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.no_spot
  }

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    spot   = { percent = 50 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [data.aws_ec2_instance_type.this]
}

run "refuses_image_that_is_gone" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.image_gone
  }

  expect_failures = [data.aws_ami.this]
}

run "refuses_image_with_more_disks" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.more_disks
  }

  expect_failures = [data.aws_ami.this]
}

run "refuses_disk_on_the_system_device" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.root_b
  }

  variables {
    data_disks = { a = { device_name = "/dev/xvdf", size = 5 }, b = { device_name = "/dev/xvdb", size = 5 } }
  }

  expect_failures = [data.aws_ami.this]
}

run "refuses_secret_parameter" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.secret_parameter
  }

  expect_failures = [data.aws_ssm_parameter.image]
}

run "refuses_disabled_key" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.key_disabled
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_with_wrong_spec" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.key_wrong_spec
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_another_region" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.key_other_region
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_bad_address_pool" {
  state_key = "refuse"
  command   = plan

  variables {
    single = { subnet_id = "subnet-0a1b2c3d4e5f60001", elastic_ip = { ipam_pool_id = "x" } }
  }

  expect_failures = [var.single]
}

run "refuses_address_pool_with_own_address" {
  state_key = "refuse"
  command   = plan

  variables {
    single = { subnet_id = "subnet-0a1b2c3d4e5f60001", elastic_ip = { ipam_pool_id = "ipam-pool-0123456789abcdef0", existing = { allocation_id = "eipalloc-0123456789abcdef0" } } }
  }

  expect_failures = [var.single]
}

run "refuses_stop_protection_with_stop_schedule" {
  state_key = "refuse"
  command   = plan

  variables {
    single = { subnet_id = "subnet-0a1b2c3d4e5f60001", stop_protection = true, schedule = { stop = "cron(0 19 ? * MON-FRI *)" } }
  }

  expect_failures = [var.single]
}

run "refuses_bad_bandwidth_weighting" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], bandwidth_weighting = "disks" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.group]
}

run "refuses_bad_license" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], license_arns = ["lic-1"] }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.group]
}

run "refuses_group_that_cannot_launch" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], suspended_processes = ["Launch"] }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.group]
}

run "refuses_retain_without_hook" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], on_abandoned_hook = "retain" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.lifecycle_hooks]
}

run "refuses_bad_abandoned_hook" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], on_abandoned_hook = "stop" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.group]
}

run "refuses_initialization_rate_without_snapshot" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", size = 5, initialization_rate = 100 } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_bad_initialization_rate" {
  state_key = "refuse"
  command   = plan

  variables {
    data_disks = { a = { device_name = "/dev/sdf", snapshot_id = "snap-0123456789abcdef0", initialization_rate = 301 } }
  }

  expect_failures = [var.data_disks]
}

run "refuses_cores_without_threads" {
  state_key = "refuse"
  command   = plan

  variables {
    cpu_options = { cores = 2 }
  }

  expect_failures = [var.cpu_options]
}

run "refuses_three_threads" {
  state_key = "refuse"
  command   = plan

  variables {
    cpu_options = { cores = 2, threads_per_core = 3 }
  }

  expect_failures = [var.cpu_options]
}

run "refuses_sev_snp_with_nested_virtualization" {
  state_key = "refuse"
  command   = plan

  variables {
    cpu_options = { sev_snp = true, nested_virtualization = true }
  }

  expect_failures = [var.cpu_options]
}

run "refuses_sev_snp_with_enclaves" {
  state_key = "refuse"
  command   = plan

  variables {
    cpu_options    = { sev_snp = true }
    nitro_enclaves = true
  }

  expect_failures = [var.cpu_options]
}

run "refuses_empty_ipv6" {
  state_key = "refuse"
  command   = plan

  variables {
    ipv6 = {}
  }

  expect_failures = [var.ipv6]
}

run "refuses_zero_ipv6_addresses" {
  state_key = "refuse"
  command   = plan

  variables {
    ipv6 = { addresses = 0 }
  }

  expect_failures = [var.ipv6]
}

run "refuses_empty_connection_tracking" {
  state_key = "refuse"
  command   = plan

  variables {
    connection_tracking = {}
  }

  expect_failures = [var.connection_tracking]
}

run "refuses_short_tcp_tracking" {
  state_key = "refuse"
  command   = plan

  variables {
    connection_tracking = { tcp_established = 59 }
  }

  expect_failures = [var.connection_tracking]
}

run "refuses_long_udp_tracking" {
  state_key = "refuse"
  command   = plan

  variables {
    connection_tracking = { udp = 61 }
  }

  expect_failures = [var.connection_tracking]
}

run "refuses_partition_number_without_partitions" {
  state_key = "refuse"
  command   = plan

  variables {
    placement = { partition_number = 1 }
  }

  expect_failures = [var.placement]
}

run "refuses_partition_number_above_partitions" {
  state_key = "refuse"
  command   = plan

  variables {
    placement = { strategy = "partition", partition_number = 3 }
  }

  expect_failures = [var.placement]
}

run "refuses_partition_number_for_group" {
  state_key = "refuse"
  command   = plan

  variables {
    single    = null
    group     = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    placement = { strategy = "partition", partition_number = 1 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.placement]
}

run "refuses_lead_without_forecast" {
  state_key = "refuse"
  command   = plan

  variables {
    single  = null
    group   = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    scaling = { forecast_lead_seconds = 60 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.scaling]
}

run "refuses_lead_of_an_hour" {
  state_key = "refuse"
  command   = plan

  variables {
    single  = null
    group   = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    scaling = { forecast = "on", forecast_lead_seconds = 3600 }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.scaling]
}

run "refuses_bad_scaling_metric" {
  state_key = "refuse"
  command   = plan

  variables {
    single  = null
    group   = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    scaling = { metrics = { memory = { target = 70, namespace = "CWAgent", name = "mem_used_percent", period = 20 } } }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.scaling]
}

run "refuses_bad_standby_servers" {
  state_key = "refuse"
  command   = plan

  variables {
    single         = null
    group          = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    rolling_update = { standby_servers = "Refresh" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  expect_failures = [var.rolling_update]
}

run "refuses_cores_that_the_type_does_not_have" {
  state_key = "refuse"
  command   = plan

  variables {
    cpu_options = { cores = 4, threads_per_core = 1 }
  }

  override_data {
    target = data.aws_ec2_instance_type.this
    values = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"], valid_cores = [1, 2], valid_threads_per_core = [1], supported_cpu_features = [], nitro_enclaves_support = "unsupported", bandwidth_weightings = [] }
  }

  expect_failures = [data.aws_ec2_instance_type.this]
}

run "refuses_threads_that_the_type_does_not_have" {
  state_key = "refuse"
  command   = plan

  variables {
    cpu_options = { cores = 2, threads_per_core = 2 }
  }

  override_data {
    target = data.aws_ec2_instance_type.this
    values = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"], valid_cores = [1, 2], valid_threads_per_core = [1], supported_cpu_features = [], nitro_enclaves_support = "unsupported", bandwidth_weightings = [] }
  }

  expect_failures = [data.aws_ec2_instance_type.this]
}

run "refuses_sev_snp_that_the_type_does_not_have" {
  state_key = "refuse"
  command   = plan

  variables {
    cpu_options = { sev_snp = true }
  }

  override_data {
    target = data.aws_ec2_instance_type.this
    values = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"], valid_cores = [1, 2], valid_threads_per_core = [1], supported_cpu_features = [], nitro_enclaves_support = "unsupported", bandwidth_weightings = [] }
  }

  expect_failures = [data.aws_ec2_instance_type.this]
}

run "refuses_enclaves_that_the_type_does_not_have" {
  state_key = "refuse"
  command   = plan

  variables {
    nitro_enclaves = true
  }

  override_data {
    target = data.aws_ec2_instance_type.this
    values = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"], valid_cores = [1, 2], valid_threads_per_core = [1], supported_cpu_features = [], nitro_enclaves_support = "unsupported", bandwidth_weightings = [] }
  }

  expect_failures = [data.aws_ec2_instance_type.this]
}

run "refuses_bandwidth_weighting_that_the_type_does_not_have" {
  state_key = "refuse"
  command   = plan

  variables {
    single = null
    group  = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], bandwidth_weighting = "vpc-1" }
  }

  override_data {
    target = data.aws_subnet.this[0]
    values = { availability_zone = "us-east-1a" }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  override_data {
    target = data.aws_ec2_instance_type.this
    values = { supported_architectures = ["arm64"], supported_usages_classes = ["on-demand", "spot"], valid_cores = [1, 2], valid_threads_per_core = [1], supported_cpu_features = [], nitro_enclaves_support = "unsupported", bandwidth_weightings = [] }
  }

  expect_failures = [data.aws_ec2_instance_type.this]
}

run "maintenance_times_of_a_single_server" {
  state_key = "maintenance"
  command   = apply

  variables {
    tags = { Team = "ops" }
    maintenance_times = {
      late  = { days = ["saturday"], start_hour = 23, hours = 2 }
      night = { days = ["thursday", "monday"], start_hour = 0, hours = 24 }
    }
  }

  assert {
    condition = jsondecode(aws_cloudcontrolapi_resource.maintenance[0].desired_state) == {
      Name = "shop-prod-web"
      TimeRanges = [
        { StartWeekDay = "saturday", StartHour = 23, EndWeekDay = "sunday", EndHour = 1 },
        { StartWeekDay = "monday", StartHour = 0, EndWeekDay = "tuesday", EndHour = 0 },
        { StartWeekDay = "thursday", StartHour = 0, EndWeekDay = "friday", EndHour = 0 },
      ]
      Tags = [
        { Key = "Application", Value = "shop" },
        { Key = "Environment", Value = "prod" },
        { Key = "ManagedBy", Value = "Terraform" },
        { Key = "Name", Value = "shop-prod-web" },
        { Key = "Team", Value = "ops" },
      ]
    }
    error_message = "Each day must be one block, also over midnight and over the end of the week."
  }

  assert {
    condition = jsondecode(aws_scheduler_schedule.maintenance[0].target[0].input) == {
      InstanceEventWindowId = "iew-0abcdef1234567890"
      AssociationTarget     = { InstanceTags = [{ Key = "Name", Value = "shop-prod-web" }] }
    }
    error_message = "The times must count for the servers with the name of this call."
  }

  assert {
    condition     = aws_instance.this["this"].tags["Name"] == "shop-prod-web"
    error_message = "The server must carry the tag that connects it."
  }

  assert {
    condition     = aws_scheduler_schedule.maintenance[0].target[0].arn == "arn:aws:scheduler:::aws-sdk:ec2:associateInstanceEventWindow" && aws_scheduler_schedule.maintenance[0].schedule_expression == "rate(1 day)" && aws_scheduler_schedule.maintenance[0].kms_key_arn == var.kms_key_arn && aws_scheduler_schedule.maintenance[0].target[0].retry_policy[0].maximum_retry_attempts == 10 && aws_scheduler_schedule.maintenance[0].target[0].retry_policy[0].maximum_event_age_in_seconds == 3600
    error_message = "A schedule must connect the times at once and once a day."
  }

  assert {
    condition     = jsonencode(keys(local.maintenance_statements)) == jsonencode(["ConnectWindow", "ReadSchedule"]) && jsonencode(local.maintenance_statements["ConnectWindow"]) == jsonencode({ actions = ["ec2:AssociateInstanceEventWindow"], resources = ["arn:aws:ec2:us-east-1:111122223333:instance-event-window/iew-0abcdef1234567890"] })
    error_message = "The role may connect only this window, and read its schedule."
  }
}

run "maintenance_times_go_away" {
  state_key = "maintenance"
  command   = apply

  assert {
    condition     = length(aws_cloudcontrolapi_resource.maintenance) == 0 && length(module.maintenance_role) == 0 && length(aws_scheduler_schedule.maintenance) == 0 && output.id == "i-0123456789abcdef0"
    error_message = "Without the input all parts must go, and the server stays."
  }
}

run "maintenance_times_of_a_group" {
  state_key = "maintenance_group"
  command   = apply

  variables {
    single            = null
    encryption        = "aws_key"
    kms_key_arn       = null
    group             = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"] }
    maintenance_times = { short = { days = ["monday", "tuesday"], start_hour = 3, hours = 2 } }
  }

  override_data {
    target = data.aws_subnet.this[1]
    values = { availability_zone = "us-east-1b" }
  }

  assert {
    condition     = one([for part in aws_launch_template.this["this"].tag_specifications : part.tags["Name"] if part.resource_type == "instance"]) == jsondecode(aws_scheduler_schedule.maintenance[0].target[0].input).AssociationTarget.InstanceTags[0].Value
    error_message = "Each new server of the group must carry the tag that connects it."
  }

  assert {
    condition     = jsonencode(keys(local.maintenance_statements)) == jsonencode(["ConnectWindow"]) && aws_scheduler_schedule.maintenance[0].kms_key_arn == null && length(local.maintenance_ranges) == 2
    error_message = "4 hours in two blocks are enough, and the key of AWS needs no right."
  }
}

run "refuses_unknown_maintenance_day" {
  state_key = "refuse"
  command   = plan

  variables {
    maintenance_times = { wrong = { days = ["Sunday"], start_hour = 2, hours = 4 } }
  }

  expect_failures = [var.maintenance_times]
}

run "refuses_maintenance_without_a_day" {
  state_key = "refuse"
  command   = plan

  variables {
    maintenance_times = { wrong = { days = [], start_hour = 2, hours = 4 } }
  }

  expect_failures = [var.maintenance_times]
}

run "refuses_maintenance_start_after_23" {
  state_key = "refuse"
  command   = plan

  variables {
    maintenance_times = { wrong = { days = ["sunday"], start_hour = 24, hours = 4 } }
  }

  expect_failures = [var.maintenance_times]
}

run "refuses_maintenance_block_of_one_hour" {
  state_key = "refuse"
  command   = plan

  variables {
    maintenance_times = { wrong = { days = ["sunday", "monday", "tuesday", "friday"], start_hour = 2, hours = 1 } }
  }

  expect_failures = [var.maintenance_times]
}

run "refuses_maintenance_block_of_more_than_a_day" {
  state_key = "refuse"
  command   = plan

  variables {
    maintenance_times = { wrong = { days = ["sunday"], start_hour = 2, hours = 25 } }
  }

  expect_failures = [var.maintenance_times]
}

run "refuses_maintenance_of_less_than_4_hours" {
  state_key = "refuse"
  command   = plan

  variables {
    maintenance_times = { wrong = { days = ["sunday"], start_hour = 2, hours = 3 } }
  }

  expect_failures = [var.maintenance_times]
}

run "refuses_maintenance_blocks_that_overlap" {
  state_key = "refuse"
  command   = plan

  variables {
    maintenance_times = {
      saturday = { days = ["saturday"], start_hour = 22, hours = 4 }
      sunday   = { days = ["sunday"], start_hour = 1, hours = 4 }
    }
  }

  expect_failures = [var.maintenance_times]
}
