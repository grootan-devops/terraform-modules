mock_provider "aws" {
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

  mock_data "aws_ssm_parameter" {
    defaults = {
      type           = "String"
      insecure_value = "ami-0fedcba9876543210"
      value          = "ami-0fedcba9876543210"
    }
  }

  # availability_zone is left to the mock, which generates a distinct value per subnet: three subnets
  # in three AZs of one VPC.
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

  mock_data "aws_iam_role" {
    defaults = {
      arn                = "arn:aws:iam::111122223333:role/existing-web"
      assume_role_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"Service\":\"ec2.amazonaws.com\"},\"Action\":\"sts:AssumeRole\"}]}"
      path               = "/"
    }
  }

  mock_resource "aws_launch_template" {
    defaults = {
      id             = "lt-0123456789abcdef0"
      arn            = "arn:aws:ec2:us-east-1:111122223333:launch-template/lt-0123456789abcdef0"
      latest_version = 3
    }
  }

  mock_resource "aws_autoscaling_group" {
    defaults = {
      id  = "orders-dev-web"
      arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-2222-3333-4444-555555555555:autoScalingGroupName/orders-dev-web"
    }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = {
      arn = "arn:aws:iam::111122223333:instance-profile/orders-dev-web"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id  = "sg-0aaaaaaaaaaaaaaa0"
      arn = "arn:aws:ec2:us-east-1:111122223333:security-group/sg-0aaaaaaaaaaaaaaa0"
    }
  }
}

override_module {
  target = module.role
  outputs = {
    arn       = "arn:aws:iam::111122223333:role/orders-dev-web"
    name      = "orders-dev-web"
    id        = "orders-dev-web"
    unique_id = "AROAEXAMPLEROLEID0001"
  }
}

override_module {
  target = module.alarms
  outputs = {
    alarm_arns = {
      in_service_instances_low = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-web-in_service_instances_low"
      max_capacity_reached     = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-web-max_capacity_reached"
      status_check_failed      = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-web-status_check_failed"
      cpu_high                 = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-web-cpu_high"
    }
    alarm_names     = {}
    mute_rule_arns  = {}
    mute_rule_names = {}
  }
}

# storage/backup (Task 1.4) is not validated yet; its outputs are pinned here.
override_module {
  target = module.backup
  outputs = {
    id              = "orders-dev-web"
    arn             = "arn:aws:backup:us-east-1:111122223333:backup-vault:orders-dev-web"
    name            = "orders-dev-web"
    vault_arn       = "arn:aws:backup:us-east-1:111122223333:backup-vault:orders-dev-web"
    backup_plan_arn = "arn:aws:backup:us-east-1:111122223333:backup-plan:00000000-1111-2222-3333-444444444444"
    role_arn        = "arn:aws:iam::111122223333:role/orders-dev-web-backup"
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    alarm_arns      = {}
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "web"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2", "subnet-0aaaaaaaaaaaaaaa3"]
  }
  image = {
    id = "ami-0123456789abcdef0"
  }
}

# ---------------------------------------------------------------------------------------------
# 1. Defaults
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = apply

  variables {
    tags = { Team = "core", Name = "spoofed", ManagedBy = "someone-else" }
  }

  assert {
    condition     = aws_launch_template.this.metadata_options[0].http_tokens == "required" && aws_launch_template.this.metadata_options[0].http_endpoint == "enabled" && aws_launch_template.this.metadata_options[0].http_put_response_hop_limit == 1 && aws_launch_template.this.metadata_options[0].instance_metadata_tags == "disabled"
    error_message = "IMDSv2 is required, the endpoint is enabled, hop limit 1, instance tags in IMDS off."
  }

  assert {
    condition     = length(aws_launch_template.this.network_interfaces) == 1 && aws_launch_template.this.network_interfaces[0].device_index == 0 && aws_launch_template.this.network_interfaces[0].associate_public_ip_address == "false"
    error_message = "One network interface at device index 0 with no public IP."
  }

  assert {
    condition     = aws_launch_template.this.network_interfaces[0].security_groups == toset([aws_security_group.this[0].id]) && length(coalesce(aws_launch_template.this.vpc_security_group_ids, [])) == 0
    error_message = "The module security group sits in the network interface and not at template top level."
  }

  assert {
    condition     = length(aws_launch_template.this.block_device_mappings) == 1 && aws_launch_template.this.block_device_mappings[0].device_name == "/dev/xvda" && aws_launch_template.this.block_device_mappings[0].ebs[0].encrypted == "true" && aws_launch_template.this.block_device_mappings[0].ebs[0].kms_key_id == var.kms_key_arn && aws_launch_template.this.block_device_mappings[0].ebs[0].delete_on_termination == "true" && aws_launch_template.this.block_device_mappings[0].ebs[0].volume_type == "gp3"
    error_message = "The root mapping uses the AMI root device name, gp3, deleted on termination, encrypted with the input key."
  }

  assert {
    condition     = aws_launch_template.this.image_id == "ami-0123456789abcdef0" && aws_launch_template.this.instance_type == "t3.micro" && aws_launch_template.this.update_default_version && aws_launch_template.this.monitoring[0].enabled == false
    error_message = "AMI ID path, t3.micro, update_default_version true, basic monitoring."
  }

  assert {
    condition     = aws_autoscaling_group.this.min_size == 2 && aws_autoscaling_group.this.max_size == 4 && var.group.desired_capacity == null
    error_message = "Group min 2, max 4, desired capacity left unmanaged (null)."
  }

  assert {
    condition     = keys(data.aws_subnet.this) == ["0", "1", "2"] && aws_autoscaling_group.this.vpc_zone_identifier == toset(var.network.subnet_ids) && length(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone])) == 3
    error_message = "Subnets are keyed by index and span three AZs."
  }

  assert {
    condition     = aws_autoscaling_group.this.health_check_type == "EC2" && aws_autoscaling_group.this.health_check_grace_period == 300 && aws_autoscaling_group.this.availability_zone_distribution[0].capacity_distribution_strategy == "balanced-best-effort"
    error_message = "Health check EC2 with a 300 s grace period; balanced-best-effort AZ distribution."
  }

  assert {
    condition     = length(aws_autoscaling_group.this.launch_template) == 1 && length(aws_autoscaling_group.this.mixed_instances_policy) == 0 && aws_autoscaling_group.this.launch_template[0].version == "3" && aws_autoscaling_group.this.launch_template[0].id == aws_launch_template.this.id
    error_message = "A single type uses the launch_template block pinned to the numbered version."
  }

  assert {
    condition     = length(aws_autoscaling_group.this.traffic_source) == 0 && length(aws_autoscaling_group.this.warm_pool) == 0 && length(aws_autoscaling_group.this.capacity_reservation_specification) == 0
    error_message = "No traffic source, no warm pool and no capacity reservation preference by default."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 0 && length(aws_vpc_security_group_egress_rule.this) == 0 && length(aws_security_group.this) == 1
    error_message = "The module security group is created with no rules (default-deny)."
  }

  assert {
    condition     = aws_launch_template.this.name == "orders-dev-web" && aws_autoscaling_group.this.name == "orders-dev-web" && aws_iam_instance_profile.this.name == "orders-dev-web" && aws_security_group.this[0].name == "orders-dev-web-instance"
    error_message = "Names follow <application>-<environment>-<name>; the security group adds -instance."
  }

  assert {
    condition     = local.tags == { Team = "core", Application = "orders", Environment = "dev", Name = "orders-dev-web", ManagedBy = "Terraform" }
    error_message = "Four governance tags win over caller tags; caller metadata is kept."
  }

  assert {
    condition     = aws_launch_template.this.tags == tomap(local.tags) && aws_iam_instance_profile.this.tags == tomap(local.tags) && alltrue([for tag in aws_autoscaling_group.this.tag : !tag.propagate_at_launch && local.tags[tag.key] == tag.value]) && length(aws_autoscaling_group.this.tag) == 5
    error_message = "The template, profile and group carry local.tags; group tags are not propagated at launch."
  }

  assert {
    condition     = length(module.role) == 1 && length(data.aws_iam_role.existing) == 0 && aws_iam_instance_profile.this.role == "orders-dev-web"
    error_message = "The instance role is created through security/iam/role and wrapped by the profile."
  }

  assert {
    condition     = length(module.alarms) == 0 && output.alarm_arns == {} && length(module.backup) == 1
    error_message = "Alarms are off by default; backup is on by default."
  }
}

# ---------------------------------------------------------------------------------------------
# 2. IMDS
# ---------------------------------------------------------------------------------------------

run "imds" {
  command = plan

  variables {
    # http_tokens is not an attribute of metadata: Terraform drops it and IMDSv2 stays required.
    metadata = { hop_limit = 2, http_endpoint = "disabled", instance_tags = "enabled", http_tokens = "optional" }
  }

  assert {
    condition     = aws_launch_template.this.metadata_options[0].http_put_response_hop_limit == 2 && aws_launch_template.this.metadata_options[0].http_endpoint == "disabled" && aws_launch_template.this.metadata_options[0].instance_metadata_tags == "enabled"
    error_message = "Hop limit 2, endpoint disabled and instance tags enabled pass through."
  }

  assert {
    condition     = aws_launch_template.this.metadata_options[0].http_tokens == "required" && !can(var.metadata.http_tokens)
    error_message = "There is no http_tokens input; the template always requires IMDSv2 tokens."
  }
}

# ---------------------------------------------------------------------------------------------
# 3. EBS encryption
# ---------------------------------------------------------------------------------------------

run "ebs_encrypted" {
  command = plan

  variables {
    root_volume = { size = 30, type = "gp3", iops = 4000, throughput = 250 }
    data_volumes = {
      data    = { device_name = "/dev/sdf", size = 100 }
      scratch = { device_name = "/dev/sdg", size = 500, type = "st1", delete_on_termination = false }
    }
  }

  assert {
    condition     = length(aws_launch_template.this.block_device_mappings) == 3 && alltrue([for mapping in aws_launch_template.this.block_device_mappings : mapping.ebs[0].encrypted == "true" && mapping.ebs[0].kms_key_id == var.kms_key_arn])
    error_message = "Every mapping (root and two data volumes) is encrypted with the input key."
  }

  assert {
    condition     = alltrue([for mapping in aws_launch_template.this.block_device_mappings : mapping.ebs[0].snapshot_id == null])
    error_message = "No mapping sets snapshot_id."
  }

  assert {
    condition     = { for mapping in aws_launch_template.this.block_device_mappings : mapping.device_name => mapping.ebs[0].delete_on_termination } == { "/dev/xvda" = "true", "/dev/sdf" = "true", "/dev/sdg" = "false" }
    error_message = "delete_on_termination is fixed true on the root and follows the input on data volumes."
  }

  assert {
    condition     = aws_launch_template.this.block_device_mappings[0].ebs[0].volume_size == 30 && aws_launch_template.this.block_device_mappings[0].ebs[0].iops == 4000 && aws_launch_template.this.block_device_mappings[0].ebs[0].throughput == 250
    error_message = "Root size, IOPS and throughput pass through."
  }

  assert {
    condition     = local.volume_tags["Backup"] == "orders-dev-web"
    error_message = "Launch-time volumes carry the backup selection tag."
  }
}

# ---------------------------------------------------------------------------------------------
# 4. Public IP opt-in
# ---------------------------------------------------------------------------------------------

run "public_ip" {
  command = plan

  variables {
    network = {
      vpc_id                      = "vpc-0123456789abcdef0"
      subnet_ids                  = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
      associate_public_ip_address = true
    }
  }

  assert {
    condition     = aws_launch_template.this.network_interfaces[0].associate_public_ip_address == "true"
    error_message = "associate_public_ip_address = true is passed to the interface."
  }
}

# ---------------------------------------------------------------------------------------------
# 5. Traffic sources
# ---------------------------------------------------------------------------------------------

run "traffic_sources" {
  command = apply

  variables {
    target_group_arns = {
      web = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/web/0123456789abcdef"
      api = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/api/fedcba9876543210"
    }
  }

  assert {
    condition     = length(aws_autoscaling_group.this.traffic_source) == 2 && alltrue([for source in aws_autoscaling_group.this.traffic_source : source.type == "elbv2"]) && toset([for source in aws_autoscaling_group.this.traffic_source : source.identifier]) == toset(values(var.target_group_arns))
    error_message = "Two target groups give two elbv2 traffic sources."
  }

  assert {
    condition     = aws_autoscaling_group.this.health_check_type == "ELB"
    error_message = "Attached target groups derive health check type ELB."
  }

  assert {
    condition     = length(aws_autoscaling_group.this.target_group_arns) == 0 && length(aws_autoscaling_group.this.load_balancers) == 0
    error_message = "target_group_arns and load_balancers are never set."
  }

  assert {
    condition     = keys(data.aws_lb_target_group.this) == ["api", "web"]
    error_message = "Target groups are read by caller label for the VPC check."
  }
}

# ---------------------------------------------------------------------------------------------
# 6. Image paths (the failing AMI cases are the V9 negative runs)
# ---------------------------------------------------------------------------------------------

run "image_ssm_path" {
  command = plan

  variables {
    image = { ssm_parameter_name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64" }
  }

  assert {
    condition     = aws_launch_template.this.image_id == "ami-0fedcba9876543210" && output.ami_id == "ami-0fedcba9876543210"
    error_message = "The template stores the AMI ID resolved from the SSM parameter, not the parameter."
  }

  assert {
    condition     = length(data.aws_ssm_parameter.ami) == 1 && data.aws_ssm_parameter.ami[0].with_decryption == false
    error_message = "The parameter is read without decryption."
  }
}

# ---------------------------------------------------------------------------------------------
# 7. Mixed instances and Spot
# ---------------------------------------------------------------------------------------------

run "mixed_and_spot" {
  command = plan

  variables {
    instance = { types = ["m6i.large", "m5.large"] }
    purchase = { on_demand_base_capacity = 1, on_demand_percentage_above_base = 25, spot_allocation_strategy = "price-capacity-optimized" }
  }

  assert {
    condition     = length(aws_autoscaling_group.this.mixed_instances_policy) == 1 && length(aws_autoscaling_group.this.launch_template) == 0
    error_message = "Two types use mixed_instances_policy and no launch_template block."
  }

  assert {
    condition     = [for override in aws_autoscaling_group.this.mixed_instances_policy[0].launch_template[0].override : override.instance_type] == ["m6i.large", "m5.large"]
    error_message = "Each instance type is an override, in order."
  }

  assert {
    condition     = aws_autoscaling_group.this.mixed_instances_policy[0].instances_distribution[0].on_demand_base_capacity == 1 && aws_autoscaling_group.this.mixed_instances_policy[0].instances_distribution[0].on_demand_percentage_above_base_capacity == 25 && aws_autoscaling_group.this.mixed_instances_policy[0].instances_distribution[0].spot_allocation_strategy == "price-capacity-optimized"
    error_message = "The Spot share fills instances_distribution."
  }

  assert {
    condition     = aws_launch_template.this.instance_type == "m6i.large" && local.spot_share
    error_message = "types[0] goes in the template; the share is Spot."
  }
}

# ---------------------------------------------------------------------------------------------
# 8. Instance refresh
# ---------------------------------------------------------------------------------------------

run "instance_refresh_default" {
  command = apply

  assert {
    condition     = length(aws_autoscaling_group.this.instance_refresh) == 1 && aws_autoscaling_group.this.instance_refresh[0].strategy == "Rolling"
    error_message = "A rolling instance refresh is configured by default."
  }

  assert {
    condition     = aws_autoscaling_group.this.instance_refresh[0].preferences[0].min_healthy_percentage == 90 && aws_autoscaling_group.this.instance_refresh[0].preferences[0].max_healthy_percentage == 100 && aws_autoscaling_group.this.instance_refresh[0].preferences[0].auto_rollback == true && aws_autoscaling_group.this.instance_refresh[0].preferences[0].skip_matching == false
    error_message = "Defaults 90 and 100 percent, auto rollback on, skip matching off."
  }

  assert {
    condition     = aws_autoscaling_group.this.launch_template[0].version == tostring(aws_launch_template.this.latest_version) && !contains(["$Latest", "$Default"], aws_autoscaling_group.this.launch_template[0].version)
    error_message = "The group pins the numbered latest version, so rollback is possible."
  }
}

run "instance_refresh_preferences" {
  command = plan

  variables {
    instance_refresh = {
      min_healthy_percentage       = 50
      max_healthy_percentage       = 150
      instance_warmup              = 120
      checkpoint_percentages       = [25, 50, 100]
      checkpoint_delay             = 600
      scale_in_protected_instances = "Wait"
      standby_instances            = "Terminate"
      alarm_names                  = ["orders-dev-web-cpu_high"]
    }
  }

  assert {
    condition     = aws_autoscaling_group.this.instance_refresh[0].preferences[0].min_healthy_percentage == 50 && aws_autoscaling_group.this.instance_refresh[0].preferences[0].max_healthy_percentage == 150 && aws_autoscaling_group.this.instance_refresh[0].preferences[0].instance_warmup == "120" && aws_autoscaling_group.this.instance_refresh[0].preferences[0].checkpoint_delay == "600"
    error_message = "Percentages and string-typed warmup and delay pass through."
  }

  assert {
    condition     = aws_autoscaling_group.this.instance_refresh[0].preferences[0].checkpoint_percentages == tolist([25, 50, 100]) && aws_autoscaling_group.this.instance_refresh[0].preferences[0].scale_in_protected_instances == "Wait" && aws_autoscaling_group.this.instance_refresh[0].preferences[0].standby_instances == "Terminate" && aws_autoscaling_group.this.instance_refresh[0].preferences[0].alarm_specification[0].alarms == tolist(["orders-dev-web-cpu_high"])
    error_message = "Checkpoints, protected and standby handling and the alarm specification pass through."
  }
}

run "instance_refresh_disabled" {
  command = plan

  variables {
    instance_refresh = { enabled = false }
  }

  assert {
    condition     = length(aws_autoscaling_group.this.instance_refresh) == 0
    error_message = "enabled = false omits the instance_refresh block."
  }
}

# ---------------------------------------------------------------------------------------------
# 9. Warm pool (Spot rejection is a V25 negative run)
# ---------------------------------------------------------------------------------------------

run "warm_pool_on" {
  command = plan

  variables {
    warm_pool = { create = true, min_size = 1, max_group_prepared_capacity = 3, reuse_on_scale_in = true }
  }

  assert {
    condition     = length(aws_autoscaling_group.this.warm_pool) == 1 && aws_autoscaling_group.this.warm_pool[0].pool_state == "Stopped" && aws_autoscaling_group.this.warm_pool[0].min_size == 1 && aws_autoscaling_group.this.warm_pool[0].max_group_prepared_capacity == 3 && aws_autoscaling_group.this.warm_pool[0].instance_reuse_policy[0].reuse_on_scale_in
    error_message = "A Stopped warm pool with the given sizes and reuse policy."
  }
}

# ---------------------------------------------------------------------------------------------
# 10. Capacity reservations
# ---------------------------------------------------------------------------------------------

run "capacity_reservation" {
  command = plan

  variables {
    capacity_reservation = { preference = "capacity-reservations-first", ids = ["cr-0123456789abcdef0", "cr-0fedcba9876543210"] }
    ha                   = { az_distribution = "reservations-then-balanced" }
  }

  assert {
    condition     = aws_autoscaling_group.this.capacity_reservation_specification[0].capacity_reservation_preference == "capacity-reservations-first" && aws_autoscaling_group.this.capacity_reservation_specification[0].capacity_reservation_target[0].capacity_reservation_ids == tolist(["cr-0123456789abcdef0", "cr-0fedcba9876543210"])
    error_message = "Preference and reservation IDs map through."
  }

  assert {
    condition     = aws_autoscaling_group.this.availability_zone_distribution[0].capacity_distribution_strategy == "reservations-then-balanced"
    error_message = "reservations-then-balanced is accepted with reservation IDs."
  }
}

# ---------------------------------------------------------------------------------------------
# 11. Role
# ---------------------------------------------------------------------------------------------

run "role_created" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    instance_profile = {
      inline_policies = { "read-config" = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"ssm:GetParameter\",\"Resource\":\"arn:aws:ssm:us-east-1:111122223333:parameter/orders/*\"}]}" }
      path            = "/workloads/"
    }
  }

  assert {
    condition     = length(module.role) == 1 && local.instance_role_service == "ec2.amazonaws.com"
    error_message = "The role child is created and trusts ec2.amazonaws.com."
  }

  assert {
    condition     = local.managed_policy_arns == tomap({ ssm = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore" })
    error_message = "managed_policy_arns = null gives the default SSM core policy."
  }

  assert {
    condition     = aws_iam_instance_profile.this.role == "orders-dev-web" && aws_iam_instance_profile.this.path == "/workloads/" && output.role_name == "orders-dev-web" && output.role_arn == "arn:aws:iam::111122223333:role/orders-dev-web"
    error_message = "The profile wraps the child role, with the given path; role outputs come from the child."
  }

  assert {
    condition     = local.role_permissions_boundary_arn == "arn:aws:iam::111122223333:policy/boundary"
    error_message = "permissions_boundary_arn is the value passed to module.role."
  }
}

run "role_partition" {
  command = plan

  variables {
    kms_key_arn      = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    instance_profile = { managed_policy_arns = {} }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn", reverse_dns_prefix = "cn.com.amazonaws" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1", name = "cn-north-1" }
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = local.instance_role_service == "ec2.amazonaws.com.cn" && local.default_managed_policy_arns.ssm == "arn:aws-cn:iam::aws:policy/AmazonSSMManagedInstanceCore"
    error_message = "The trust principal and the default policy ARN follow the partition."
  }

  assert {
    condition     = length(local.managed_policy_arns) == 0
    error_message = "managed_policy_arns = {} attaches no managed policy."
  }
}

run "role_existing" {
  command = plan

  variables {
    instance_profile = { role_name = "existing-web" }
  }

  assert {
    condition     = length(module.role) == 0 && length(data.aws_iam_role.existing) == 1
    error_message = "An existing role skips the child and is read by name."
  }

  assert {
    condition     = aws_iam_instance_profile.this.role == "existing-web" && aws_iam_instance_profile.this.name == "orders-dev-web" && output.role_arn == "arn:aws:iam::111122223333:role/existing-web" && output.role_name == "existing-web"
    error_message = "The profile wraps the existing role and keeps the rendered name."
  }
}

# ---------------------------------------------------------------------------------------------
# 12. Security group
# ---------------------------------------------------------------------------------------------

run "security_group_rules" {
  command = apply

  variables {
    network = {
      vpc_id             = "vpc-0123456789abcdef0"
      subnet_ids         = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
      security_group_ids = ["sg-0bbbbbbbbbbbbbbb1"]
    }
    security_group = {
      ingress = {
        alb = { ip_protocol = "tcp", from_port = 8080, to_port = 8080, referenced_security_group_id = "sg-0cccccccccccccc01", description = "From the load balancer" }
      }
      egress = {
        https = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16", description = "HTTPS to the VPC (SSM endpoints)" }
        icmp  = { ip_protocol = "icmp", from_port = 8, to_port = 0, cidr_ipv4 = "10.0.0.0/16" }
      }
    }
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["alb"].referenced_security_group_id == "sg-0cccccccccccccc01" && aws_vpc_security_group_ingress_rule.this["alb"].from_port == 8080 && aws_vpc_security_group_ingress_rule.this["alb"].security_group_id == aws_security_group.this[0].id
    error_message = "The ingress rule from a referenced group is created on the module group."
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.this["https"].cidr_ipv4 == "10.0.0.0/16" && aws_vpc_security_group_egress_rule.this["https"].ip_protocol == "tcp" && aws_vpc_security_group_egress_rule.this["icmp"].from_port == 8
    error_message = "Egress HTTPS and ICMP (type 8, code 0) rules are created."
  }

  assert {
    condition     = aws_launch_template.this.network_interfaces[0].security_groups == toset([aws_security_group.this[0].id, "sg-0bbbbbbbbbbbbbbb1"])
    error_message = "The interface carries the module group and the caller groups."
  }
}

run "security_group_caller_only" {
  command = plan

  variables {
    network = {
      vpc_id             = "vpc-0123456789abcdef0"
      subnet_ids         = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
      security_group_ids = ["sg-0bbbbbbbbbbbbbbb1", "sg-0bbbbbbbbbbbbbbb2"]
    }
    security_group = { create = false }
  }

  assert {
    condition     = length(aws_security_group.this) == 0 && aws_launch_template.this.network_interfaces[0].security_groups == toset(["sg-0bbbbbbbbbbbbbbb1", "sg-0bbbbbbbbbbbbbbb2"]) && output.security_group_id == null
    error_message = "create = false uses only the caller groups; security_group_id is null."
  }
}

run "security_group_public_opt_in" {
  command = plan

  variables {
    security_group = {
      allow_public_ingress = true
      ingress = {
        https    = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "0.0.0.0/0" }
        https_v6 = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv6 = "::/0" }
      }
    }
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 2 && aws_vpc_security_group_ingress_rule.this["https_v6"].cidr_ipv6 == "::/0"
    error_message = "Public ingress is accepted with the explicit opt-in."
  }
}

# ---------------------------------------------------------------------------------------------
# 13. Backup
# ---------------------------------------------------------------------------------------------

run "backup_default" {
  command = plan

  assert {
    condition     = length(module.backup) == 1 && local.backup_vault.create == true && local.backup_vault.arn == null
    error_message = "The backup child is called and creates the vault."
  }

  assert {
    condition     = local.backup_rules.daily.schedule == "cron(0 5 ? * * *)" && local.backup_rules.daily.lifecycle.delete_after == 35 && length(local.backup_rules.daily.copy_actions) == 0
    error_message = "One daily rule at 05:00 UTC, 35 days, no copy."
  }

  assert {
    condition     = keys(local.backup_selections) == ["ebs"] && !can(local.backup_selections.ebs.resources) && local.backup_selections.ebs.conditions.string_equals == [{ key = "aws:ResourceTag/Backup", value = "orders-dev-web" }]
    error_message = "Selection ebs matches the Backup tag only and lists no resources."
  }

  assert {
    condition     = [for spec in aws_launch_template.this.tag_specifications : spec.resource_type] == ["instance", "volume", "network-interface"] && aws_launch_template.this.tag_specifications[1].tags["Backup"] == "orders-dev-web" && !contains(keys(aws_launch_template.this.tag_specifications[0].tags), "Backup") && !contains(keys(aws_launch_template.this.tag_specifications[2].tags), "Backup")
    error_message = "Only the volume tag specification carries Backup = <rendered_name>."
  }

  assert {
    condition     = output.backup_tag == { key = "Backup", value = "orders-dev-web" } && aws_launch_template.this.tag_specifications[1].tags[output.backup_tag.key] == local.backup_selections.ebs.conditions.string_equals[0].value
    error_message = "The backup_tag output equals the volume tag and the selection condition."
  }
}

run "backup_existing_vault" {
  command = plan

  variables {
    backup = {
      vault             = "existing"
      vault_arn         = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-ec2"
      retention_days    = 14
      schedule          = "cron(0 2 ? * * *)"
      copy_to_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:dr-ec2"
    }
  }

  assert {
    condition     = local.backup_vault == { create = false, arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-ec2" }
    error_message = "vault = existing passes the vault ARN and creates none."
  }

  assert {
    condition     = local.backup_rules.daily.copy_actions == { copy = { destination_vault_arn = "arn:aws:backup:us-west-2:111122223333:backup-vault:dr-ec2", lifecycle = { delete_after = 14 } } } && local.backup_rules.daily.lifecycle.delete_after == 14 && local.backup_rules.daily.schedule == "cron(0 2 ? * * *)"
    error_message = "Retention, schedule and the cross-Region copy pass through."
  }
}

run "backup_off" {
  command = plan

  variables {
    backup = { create = false }
  }

  assert {
    condition     = length(module.backup) == 0 && output.backup_plan_arn == null && output.backup_vault_arn == null && output.backup_tag == null
    error_message = "backup.create = false calls no child and nulls the backup outputs."
  }

  assert {
    condition     = !contains(keys(aws_launch_template.this.tag_specifications[1].tags), "Backup")
    error_message = "Volumes carry no Backup tag when backup is off."
  }
}

# ---------------------------------------------------------------------------------------------
# 14. Alarms
# ---------------------------------------------------------------------------------------------

run "alarms_on" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts" }
  }

  assert {
    condition     = length(module.alarms) == 1 && keys(local.alarm_definitions) == ["cpu_high", "in_service_instances_low", "max_capacity_reached", "status_check_failed"]
    error_message = "alarms.create gives the four alarm keys."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarm_definitions) : alarm.dimensions == { AutoScalingGroupName = "orders-dev-web" }])
    error_message = "Every alarm uses the AutoScalingGroupName dimension of the group."
  }

  assert {
    condition     = local.alarm_definitions.in_service_instances_low.threshold == 2 && local.alarm_definitions.in_service_instances_low.namespace == "AWS/AutoScaling" && local.alarm_definitions.in_service_instances_low.treat_missing_data == "breaching" && local.alarm_definitions.max_capacity_reached.threshold == 4 && local.alarm_definitions.cpu_high.threshold == 90 && local.alarm_definitions.status_check_failed.threshold == 1
    error_message = "Default thresholds: min_size, max_size, 90 percent CPU, 1 failed status check."
  }

  assert {
    condition     = length(output.alarm_arns) == 4 && alltrue([for key, arn in output.alarm_arns : module.alarms[0].alarm_arns[key] == arn])
    error_message = "alarm_arns passes the child output through."
  }
}

run "alarms_disabled_and_thresholds" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts", disabled = ["status_check_failed"], thresholds = { cpu_high = 75 } }
  }

  assert {
    condition     = !contains(keys(local.alarm_definitions), "status_check_failed") && local.alarm_definitions.cpu_high.threshold == 75
    error_message = "disabled skips a key and thresholds override by key."
  }
}

run "alarms_scale_to_zero" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1"] }
    ha      = { multi_az = false }
    group   = { min_size = 0, max_size = 2 }
    alarms  = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts" }
  }

  assert {
    condition     = !contains(keys(local.alarm_definitions), "in_service_instances_low") && contains(keys(local.alarm_definitions), "max_capacity_reached")
    error_message = "min_size = 0 omits in_service_instances_low."
  }
}

run "alarms_fixed_size" {
  command = plan

  variables {
    group  = { min_size = 2, max_size = 2 }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops-alerts" }
  }

  assert {
    condition     = !contains(keys(local.alarm_definitions), "max_capacity_reached") && contains(keys(local.alarm_definitions), "in_service_instances_low")
    error_message = "max_size = min_size omits max_capacity_reached."
  }
}

# ---------------------------------------------------------------------------------------------
# 15. Outputs
# ---------------------------------------------------------------------------------------------

run "outputs" {
  command = apply

  assert {
    condition     = output.id == "orders-dev-web" && output.name == "orders-dev-web" && output.autoscaling_group_name == output.name && output.arn == aws_autoscaling_group.this.arn && output.autoscaling_group_arn == output.arn
    error_message = "id, name and arn come from the group; the plan-named aliases match."
  }

  assert {
    condition     = output.launch_template_id == "lt-0123456789abcdef0" && output.launch_template_arn != null && output.launch_template_latest_version == 3
    error_message = "Launch template ID, ARN and numbered latest version."
  }

  assert {
    condition     = output.instance_profile_arn == "arn:aws:iam::111122223333:instance-profile/orders-dev-web" && output.instance_profile_name == "orders-dev-web" && output.role_arn != null && output.role_name != null
    error_message = "Profile and role outputs are set."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" && output.ami_id == "ami-0123456789abcdef0" && output.security_group_id == "sg-0aaaaaaaaaaaaaaa0"
    error_message = "kms_key_arn is read back; AMI and security group IDs are set."
  }

  assert {
    condition     = output.backup_plan_arn != null && output.backup_vault_arn == "arn:aws:backup:us-east-1:111122223333:backup-vault:orders-dev-web" && output.alarm_arns == {}
    error_message = "Backup outputs are set by default; alarm_arns is empty with alarms off."
  }
}

run "outputs_null_cases" {
  command = plan

  variables {
    network = {
      vpc_id             = "vpc-0123456789abcdef0"
      subnet_ids         = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"]
      security_group_ids = ["sg-0bbbbbbbbbbbbbbb1"]
    }
    security_group = { create = false }
    backup         = { create = false }
  }

  assert {
    condition     = output.security_group_id == null && output.backup_plan_arn == null && output.backup_vault_arn == null && output.backup_tag == null && output.alarm_arns == {}
    error_message = "Optional outputs are null (or empty) when their switch is off."
  }
}

# ---------------------------------------------------------------------------------------------
# 16. Tags
# ---------------------------------------------------------------------------------------------

run "tags_cap_and_rules" {
  command = plan

  variables {
    tags = merge({ for index in range(44) : "key${index}" => "value${index}" }, { Name = "spoofed", Backup = "spoofed" })
    security_group = {
      ingress = { alb = { ip_protocol = "tcp", from_port = 80, to_port = 80, referenced_security_group_id = "sg-0cccccccccccccc01" } }
      egress  = { https = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" } }
    }
  }

  assert {
    condition     = length(var.tags) == 46 && length(local.tags) == 49 && length(local.volume_tags) == 49 && local.volume_tags["Backup"] == "orders-dev-web" && local.tags["Name"] == "orders-dev-web"
    error_message = "46 caller tags are accepted; governance and Backup values win."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["alb"].tags["Name"] == "orders-dev-web-instance-alb" && aws_vpc_security_group_egress_rule.this["https"].tags["Name"] == "orders-dev-web-instance-https" && aws_security_group.this[0].tags["Name"] == "orders-dev-web-instance"
    error_message = "Rule resources and the group override only Name."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["alb"].tags["Application"] == "orders" && aws_vpc_security_group_ingress_rule.this["alb"].tags["key0"] == "value0"
    error_message = "Rule resources carry governance and caller tags."
  }
}

run "tags_46_backup_off" {
  command = plan

  variables {
    tags   = { for index in range(46) : "key${index}" => "value${index}" }
    backup = { create = false }
  }

  assert {
    condition     = length(local.tags) == 50 && tomap(local.volume_tags) == tomap(local.tags)
    error_message = "46 distinct caller tags are accepted when no Backup tag is added."
  }
}

# ---------------------------------------------------------------------------------------------
# Single instance (min = max = 1)
# ---------------------------------------------------------------------------------------------

run "single_instance" {
  command = plan

  variables {
    network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1"] }
    ha      = { multi_az = false }
    group   = { min_size = 1, max_size = 1 }
  }

  assert {
    condition     = aws_autoscaling_group.this.min_size == 1 && aws_autoscaling_group.this.max_size == 1 && aws_autoscaling_group.this.vpc_zone_identifier == toset(["subnet-0aaaaaaaaaaaaaaa1"])
    error_message = "A single instance is a group of one in one subnet."
  }
}

# =============================================================================================
# Negative runs: one or more per validation (V1 to V32 from the spec, plus identity checks).
# Each carries "# expect:" with a fragment of the intended error message.
# =============================================================================================

# --- Identity ---------------------------------------------------------------------------------

run "environment_qa_fails" {
  # expect: Allowed values: dev, staging, prod
  command = plan
  variables { environment = "qa" }
  expect_failures = [var.environment]
}

run "application_characters_fail" {
  # expect: application is "orders.web"
  command = plan
  variables { application = "orders.web" }
  expect_failures = [var.application]
}

run "application_sg_prefix_fails" {
  # expect: does not start with sg-
  command = plan
  variables { application = "sg-orders" }
  expect_failures = [var.application]
}

run "name_characters_fail" {
  # expect: name is "web app"
  command = plan
  variables { name = "web app" }
  expect_failures = [var.name]
}

run "v1_rendered_name_too_long_fails" {
  # expect: Allowed: at most 100, so every derived name
  command = plan
  variables { name = "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijklmn" }
  expect_failures = [var.name]
}

run "permissions_boundary_fails" {
  # expect: permissions_boundary_arn is "arn:aws:iam::111122223333:role/boundary"
  command = plan
  variables { permissions_boundary_arn = "arn:aws:iam::111122223333:role/boundary" }
  expect_failures = [var.permissions_boundary_arn]
}

# --- V2 KMS -----------------------------------------------------------------------------------
# A null kms_key_arn has no negative run: Terraform reports a null for a required variable with
# nullable = false as "Required variable not set" before any validation block runs, so it is not a
# checkable failure that expect_failures can name. nullable = false (and no default) is the enforcement.

run "v2_kms_alias_fails" {
  # expect: Aliases and AWS managed keys are not accepted
  command = plan
  variables { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/ebs" }
  expect_failures = [var.kms_key_arn]
}

run "v2_kms_alias_name_fails" {
  # expect: Aliases and AWS managed keys are not accepted
  command = plan
  variables { kms_key_arn = "alias/aws/ebs" }
  expect_failures = [var.kms_key_arn]
}


run "v2_kms_other_account_fails" {
  # expect: must name a key in the caller's account
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "000000000000"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "v2_kms_disabled_fails" {
  # expect: must name an enabled key
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "v2_kms_pending_deletion_fails" {
  # expect: must name an enabled key
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "PendingDeletion"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "v2_kms_aws_managed_fails" {
  # expect: must name a customer managed key
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "v2_kms_rsa_encrypt_fails" {
  # expect: must name a key with spec SYMMETRIC_DEFAULT
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "v2_kms_ecc_sign_fails" {
  # expect: must name a key with usage ENCRYPT_DECRYPT
  command = plan
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "ECC_NIST_P256"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

run "v2_kms_other_region_fails" {
  # expect: must name a key in partition aws and Region us-east-1
  command = plan
  variables { kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e" }
  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
  expect_failures = [data.aws_kms_key.this]
}

# --- V3 network patterns ----------------------------------------------------------------------

run "v3_vpc_id_fails" {
  # expect: network.vpc_id is "vpc-xyz"
  command = plan
  variables { network = { vpc_id = "vpc-xyz", subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"] } }
  expect_failures = [var.network]
}

run "v3_subnet_id_fails" {
  # expect: Allowed: a non-empty list of unique subnet IDs
  command = plan
  variables { network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "sn-12345678"] } }
  expect_failures = [var.network]
}

run "v3_subnets_empty_fails" {
  # expect: Allowed: a non-empty list of unique subnet IDs
  command = plan
  variables { network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = [] } }
  expect_failures = [var.network]
}

run "v3_security_group_id_fails" {
  # expect: Allowed: a list of unique security group IDs
  command = plan
  variables { network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"], security_group_ids = ["default"] } }
  expect_failures = [var.network]
}

# --- V4 subnet VPC ----------------------------------------------------------------------------

run "v4_subnet_other_vpc_fails" {
  # expect: Allowed: subnets in network.vpc_id vpc-0123456789abcdef0
  command = plan
  override_data {
    target = data.aws_subnet.this
    values = { vpc_id = "vpc-0fffffffffffffff0" }
  }
  expect_failures = [data.aws_subnet.this]
}

# --- V5 HA ------------------------------------------------------------------------------------

run "v5_multi_az_one_az_fails" {
  # expect: with multi_az = true, subnets in at least 2 AZs
  command = plan
  override_data {
    target = data.aws_subnet.this
    values = { vpc_id = "vpc-0123456789abcdef0", availability_zone = "us-east-1a" }
  }
  expect_failures = [aws_autoscaling_group.this]
}

run "v5_multi_az_min_size_one_fails" {
  # expect: with multi_az, min_size >= 2
  command = plan
  variables { group = { min_size = 1, max_size = 2 } }
  expect_failures = [var.ha]
}

run "v5_multi_az_one_subnet_fails" {
  # expect: with multi_az, min_size >= 2 and at least 2 subnets
  command = plan
  variables { network = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1"] } }
  expect_failures = [var.ha]
}

run "v5_single_az_two_azs_fails" {
  # expect: with multi_az = false, every subnet in one AZ
  command = plan
  variables {
    ha    = { multi_az = false }
    group = { min_size = 1, max_size = 1 }
  }
  expect_failures = [aws_autoscaling_group.this]
}

# --- V6 security group presence ---------------------------------------------------------------

run "v6_no_security_group_fails" {
  # expect: with create = false, at least one caller security group
  command = plan
  variables { security_group = { create = false } }
  expect_failures = [var.security_group]
}

run "v6_rules_without_group_fails" {
  # expect: Allowed: rules only on the group this module creates
  command = plan
  variables {
    network        = { vpc_id = "vpc-0123456789abcdef0", subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0aaaaaaaaaaaaaaa2"], security_group_ids = ["sg-0bbbbbbbbbbbbbbb1"] }
    security_group = { create = false, egress = { https = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" } } }
  }
  expect_failures = [var.security_group]
}

run "security_group_key_fails" {
  # expect: security_group rule keys ["HTTPS"] are invalid
  command = plan
  variables { security_group = { egress = { HTTPS = { ip_protocol = "tcp", from_port = 443, to_port = 443, cidr_ipv4 = "10.0.0.0/16" } } } }
  expect_failures = [var.security_group]
}

# --- V7 rules ---------------------------------------------------------------------------------

run "v7_two_sources_fails" {
  # expect: without exactly one source or destination: ["ingress.web"]
  command = plan
  variables { security_group = { ingress = { web = { ip_protocol = "tcp", from_port = 80, to_port = 80, cidr_ipv4 = "10.0.0.0/16", referenced_security_group_id = "sg-0cccccccccccccc01" } } } }
  expect_failures = [var.security_group]
}

run "v7_no_source_fails" {
  # expect: without exactly one source or destination: ["egress.web"]
  command = plan
  variables { security_group = { egress = { web = { ip_protocol = "tcp", from_port = 80, to_port = 80 } } } }
  expect_failures = [var.security_group]
}

run "v7_all_protocol_with_ports_fails" {
  # expect: with missing or forbidden ports: ["egress.all"]
  command = plan
  variables { security_group = { egress = { all = { ip_protocol = "-1", from_port = 0, to_port = 65535, cidr_ipv4 = "10.0.0.0/16" } } } }
  expect_failures = [var.security_group]
}

run "v7_tcp_without_ports_fails" {
  # expect: with missing or forbidden ports: ["ingress.web"]
  command = plan
  variables { security_group = { ingress = { web = { ip_protocol = "tcp", cidr_ipv4 = "10.0.0.0/16" } } } }
  expect_failures = [var.security_group]
}

run "v7_from_greater_than_to_fails" {
  # expect: with an invalid port range
  command = plan
  variables { security_group = { ingress = { web = { ip_protocol = "tcp", from_port = 8080, to_port = 80, cidr_ipv4 = "10.0.0.0/16" } } } }
  expect_failures = [var.security_group]
}

run "v7_protocol_fails" {
  # expect: with an invalid ip_protocol
  command = plan
  variables { security_group = { ingress = { web = { ip_protocol = "http", from_port = 80, to_port = 80, cidr_ipv4 = "10.0.0.0/16" } } } }
  expect_failures = [var.security_group]
}

run "v7_malformed_source_fails" {
  # expect: with a malformed source or destination
  command = plan
  variables { security_group = { ingress = { web = { ip_protocol = "tcp", from_port = 80, to_port = 80, cidr_ipv4 = "10.0.0.300/16" } } } }
  expect_failures = [var.security_group]
}

# --- V8 image ---------------------------------------------------------------------------------

run "v8_both_image_sources_fail" {
  # expect: Allowed: exactly one of the two
  command = plan
  variables { image = { id = "ami-0123456789abcdef0", ssm_parameter_name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64" } }
  expect_failures = [var.image]
}

run "v8_no_image_source_fails" {
  # expect: Allowed: exactly one of the two
  command = plan
  variables { image = {} }
  expect_failures = [var.image]
}

run "v8_bad_ami_id_fails" {
  # expect: Allowed: id matching ^ami-[0-9a-f]{8,17}$
  command = plan
  variables { image = { id = "ami-XYZ" } }
  expect_failures = [var.image]
}

run "v8_bad_ssm_name_fails" {
  # expect: ssm_parameter_name a parameter path starting with /
  command = plan
  variables { image = { ssm_parameter_name = "al2023-latest" } }
  expect_failures = [var.image]
}

# --- V9 AMI and instance type -----------------------------------------------------------------

run "v9_ami_pending_fails" {
  # expect: is in state pending. Allowed: available
  command = plan
  override_data {
    target = data.aws_ami.this
    values = {
      id                    = "ami-0123456789abcdef0"
      state                 = "pending"
      architecture          = "x86_64"
      root_device_type      = "ebs"
      root_device_name      = "/dev/xvda"
      block_device_mappings = [{ device_name = "/dev/xvda", ebs = { volume_size = "8" }, no_device = "", virtual_name = "" }]
    }
  }
  expect_failures = [data.aws_ami.this]
}

run "v9_ami_instance_store_fails" {
  # expect: has root device type instance-store
  command = plan
  override_data {
    target = data.aws_ami.this
    values = {
      id                    = "ami-0123456789abcdef0"
      state                 = "available"
      architecture          = "x86_64"
      root_device_type      = "instance-store"
      root_device_name      = "/dev/sda1"
      block_device_mappings = []
    }
  }
  expect_failures = [data.aws_ami.this]
}

run "v9_ami_wrong_architecture_fails" {
  # expect: but AMI ami-0123456789abcdef0 is x86_64
  command = plan
  override_data {
    target = data.aws_ec2_instance_type.this
    values = {
      supported_architectures     = ["arm64"]
      ebs_encryption_support      = "supported"
      supported_root_device_types = ["ebs"]
      supported_usages_classes    = ["on-demand", "spot"]
    }
  }
  expect_failures = [data.aws_ec2_instance_type.this]
}

run "v9_ami_extra_ebs_mapping_fails" {
  # expect: has EBS mappings besides the root device /dev/xvda
  command = plan
  override_data {
    target = data.aws_ami.this
    values = {
      id               = "ami-0123456789abcdef0"
      state            = "available"
      architecture     = "x86_64"
      root_device_type = "ebs"
      root_device_name = "/dev/xvda"
      block_device_mappings = [
        { device_name = "/dev/xvda", ebs = { volume_size = "8" }, no_device = "", virtual_name = "" },
        { device_name = "/dev/xvdb", ebs = { volume_size = "100" }, no_device = "", virtual_name = "" },
      ]
    }
  }
  expect_failures = [data.aws_ami.this]
}

run "v9_type_without_ebs_root_fails" {
  # expect: Allowed: types that support an EBS root volume
  command = plan
  override_data {
    target = data.aws_ec2_instance_type.this
    values = {
      supported_architectures     = ["x86_64"]
      ebs_encryption_support      = "supported"
      supported_root_device_types = ["instance-store"]
      supported_usages_classes    = ["on-demand", "spot"]
    }
  }
  expect_failures = [data.aws_ec2_instance_type.this]
}

# --- V10 SSM parameter type -------------------------------------------------------------------

run "v10_secure_string_fails" {
  # expect: is a SecureString parameter
  command = plan
  variables { image = { ssm_parameter_name = "/orders/ami" } }
  override_data {
    target = data.aws_ssm_parameter.ami
    values = { type = "SecureString", insecure_value = "ami-0fedcba9876543210" }
  }
  expect_failures = [data.aws_ssm_parameter.ami]
}

# --- V11 instance types -----------------------------------------------------------------------

run "v11_types_empty_fails" {
  # expect: Allowed: a non-empty list of unique instance types
  command = plan
  variables { instance = { types = [] } }
  expect_failures = [var.instance]
}

run "v11_types_duplicate_fails" {
  # expect: Allowed: a non-empty list of unique instance types
  command = plan
  variables { instance = { types = ["m5.large", "m5.large"] } }
  expect_failures = [var.instance]
}

run "v11_types_pattern_fails" {
  # expect: Allowed: a non-empty list of unique instance types
  command = plan
  variables { instance = { types = ["M5.Large"] } }
  expect_failures = [var.instance]
}

run "v11_encryption_unsupported_fails" {
  # expect: does not support EBS encryption
  command = plan
  override_data {
    target = data.aws_ec2_instance_type.this
    values = {
      supported_architectures     = ["x86_64"]
      ebs_encryption_support      = "unsupported"
      supported_root_device_types = ["ebs"]
      supported_usages_classes    = ["on-demand"]
    }
  }
  expect_failures = [data.aws_ec2_instance_type.this]
}

run "v11_cpu_credits_fails" {
  # expect: Allowed: null, standard or unlimited
  command = plan
  variables { instance = { cpu_credits = "boost" } }
  expect_failures = [var.instance]
}

# --- V12 volume types and arguments -----------------------------------------------------------

run "v12_root_st1_fails" {
  # expect: st1 and sc1 HDD volumes cannot be boot volumes
  command = plan
  variables { root_volume = { type = "st1", size = 500 } }
  expect_failures = [var.root_volume]
}

run "v12_root_iops_on_gp2_fails" {
  # expect: root_volume has type "gp2" and iops 3000
  command = plan
  variables { root_volume = { type = "gp2", iops = 3000 } }
  expect_failures = [var.root_volume]
}

run "v12_root_io1_without_iops_fails" {
  # expect: root_volume has type "io1" and iops null
  command = plan
  variables { root_volume = { type = "io1", size = 50 } }
  expect_failures = [var.root_volume]
}

run "v12_root_throughput_on_io1_fails" {
  # expect: root_volume has type "io1" and throughput 250
  command = plan
  variables { root_volume = { type = "io1", iops = 1000, throughput = 250 } }
  expect_failures = [var.root_volume]
}

run "v12_root_throughput_too_high_fails" {
  # expect: root_volume has type "gp3" and throughput 2001
  command = plan
  variables { root_volume = { type = "gp3", throughput = 2001 } }
  expect_failures = [var.root_volume]
}

run "v12_root_size_fails" {
  # expect: root_volume has type "io1" and size 2
  command = plan
  variables { root_volume = { type = "io1", iops = 100, size = 2 } }
  expect_failures = [var.root_volume]
}

run "v12_data_type_fails" {
  # expect: data_volumes with an invalid type
  command = plan
  variables { data_volumes = { data = { device_name = "/dev/sdf", size = 100, type = "gp4" } } }
  expect_failures = [var.data_volumes]
}

run "v12_data_iops_on_gp2_fails" {
  # expect: data_volumes with invalid iops
  command = plan
  variables { data_volumes = { data = { device_name = "/dev/sdf", size = 100, type = "gp2", iops = 3000 } } }
  expect_failures = [var.data_volumes]
}

run "v12_data_throughput_on_io1_fails" {
  # expect: data_volumes with invalid throughput
  command = plan
  variables { data_volumes = { data = { device_name = "/dev/sdf", size = 100, type = "io1", iops = 1000, throughput = 250 } } }
  expect_failures = [var.data_volumes]
}

run "v12_data_sc1_too_small_fails" {
  # expect: data_volumes with an invalid size
  command = plan
  variables { data_volumes = { cold = { device_name = "/dev/sdf", size = 100, type = "sc1" } } }
  expect_failures = [var.data_volumes]
}

run "data_volumes_key_fails" {
  # expect: data_volumes keys ["Data"] are invalid
  command = plan
  variables { data_volumes = { Data = { device_name = "/dev/sdf", size = 100 } } }
  expect_failures = [var.data_volumes]
}

# --- V13 device names -------------------------------------------------------------------------

run "v13_duplicate_device_names_fail" {
  # expect: are not unique or are empty
  command = plan
  variables { data_volumes = { a = { device_name = "/dev/sdf", size = 10 }, b = { device_name = "/dev/sdf", size = 20 } } }
  expect_failures = [var.data_volumes]
}

run "v13_device_equals_root_fails" {
  # expect: data_volumes uses the AMI root device name /dev/xvda
  command = plan
  variables { data_volumes = { a = { device_name = "/dev/xvda", size = 10 } } }
  expect_failures = [data.aws_ami.this]
}

# --- V14 user data ----------------------------------------------------------------------------

run "v14_user_data_too_large_fails" {
  # expect: Allowed: at most 16,384 (16 KB)
  command = plan
  variables { instance = { user_data = join("", [for index in range(1000) : "echo hello world"]) } }
  expect_failures = [var.instance]
}

# --- V15 metadata -----------------------------------------------------------------------------

run "v15_hop_limit_zero_fails" {
  # expect: metadata.hop_limit is 0
  command = plan
  variables { metadata = { hop_limit = 0 } }
  expect_failures = [var.metadata]
}

run "v15_hop_limit_65_fails" {
  # expect: metadata.hop_limit is 65
  command = plan
  variables { metadata = { hop_limit = 65 } }
  expect_failures = [var.metadata]
}

run "v15_endpoint_value_fails" {
  # expect: metadata has http_endpoint "on"
  command = plan
  variables { metadata = { http_endpoint = "on" } }
  expect_failures = [var.metadata]
}

# --- V16 to V19, V27 group --------------------------------------------------------------------

run "v16_max_below_min_fails" {
  # expect: Allowed: whole numbers with 0 <= min_size <= max_size
  command = plan
  variables { group = { min_size = 3, max_size = 2 } }
  expect_failures = [var.group]
}

run "v16_desired_out_of_range_fails" {
  # expect: desired_capacity 9
  command = plan
  variables { group = { min_size = 2, max_size = 4, desired_capacity = 9 } }
  expect_failures = [var.group]
}

run "v17_lifetime_fails" {
  # expect: group.max_instance_lifetime is 3600
  command = plan
  variables { group = { max_instance_lifetime = 3600 } }
  expect_failures = [var.group]
}

run "v18_termination_policy_fails" {
  # expect: group.termination_policies has ["Random"]
  command = plan
  variables { group = { termination_policies = ["OldestInstance", "Random"] } }
  expect_failures = [var.group]
}

run "v19_health_check_type_fails" {
  # expect: group has health_check_type "EBS"
  command = plan
  variables { group = { health_check_type = "EBS" } }
  expect_failures = [var.group]
}

run "v27_service_linked_role_fails" {
  # expect: group.service_linked_role_arn is "arn:aws:iam::111122223333:role/MyAutoScalingRole"
  command = plan
  variables { group = { service_linked_role_arn = "arn:aws:iam::111122223333:role/MyAutoScalingRole" } }
  expect_failures = [var.group]
}

# --- V20, V21 target groups -------------------------------------------------------------------

run "v20_target_group_other_account_fails" {
  # expect: are not in account 111122223333, Region us-east-1
  command = plan
  variables { target_group_arns = { web = "arn:aws:elasticloadbalancing:us-east-1:000000000000:targetgroup/web/0123456789abcdef" } }
  expect_failures = [aws_autoscaling_group.this]
}

run "v20_target_group_other_region_fails" {
  # expect: are not in account 111122223333, Region us-east-1
  command = plan
  variables { target_group_arns = { web = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/web/0123456789abcdef" } }
  expect_failures = [aws_autoscaling_group.this]
}

run "v20_target_group_wrong_service_fails" {
  # expect: Allowed: at most 50 target group ARNs
  command = plan
  variables { target_group_arns = { web = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/web/0123456789abcdef" } }
  expect_failures = [var.target_group_arns]
}

run "v20_target_group_count_fails" {
  # expect: target_group_arns has 51 entries
  command = plan
  variables { target_group_arns = { for index in range(51) : "tg${index}" => "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/tg${index}/0123456789abcdef" } }
  expect_failures = [var.target_group_arns]
}

run "v21_target_group_other_vpc_fails" {
  # expect: Allowed: target groups in network.vpc_id
  command = plan
  variables { target_group_arns = { web = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/web/0123456789abcdef" } }
  override_data {
    target = data.aws_lb_target_group.this
    values = { vpc_id = "vpc-0fffffffffffffff0" }
  }
  expect_failures = [data.aws_lb_target_group.this]
}

# --- V22, V23 distribution and reservations ---------------------------------------------------

run "v22_distribution_value_fails" {
  # expect: ha.az_distribution is "round-robin"
  command = plan
  variables { ha = { az_distribution = "round-robin" } }
  expect_failures = [var.ha]
}

run "v22_reservations_without_reservation_fails" {
  # expect: reservations-then-balanced needs capacity_reservation.ids
  command = plan
  variables { ha = { az_distribution = "reservations-then-balanced" } }
  expect_failures = [var.ha]
}

run "v23_preference_value_fails" {
  # expect: capacity_reservation.preference is "always"
  command = plan
  variables { capacity_reservation = { preference = "always" } }
  expect_failures = [var.capacity_reservation]
}

run "v23_ids_and_groups_fail" {
  # expect: Allowed: ids or resource_group_arns, not both
  command = plan
  variables { capacity_reservation = { preference = "capacity-reservations-only", ids = ["cr-0123456789abcdef0"], resource_group_arns = ["arn:aws:resource-groups:us-east-1:111122223333:group/reservations"] } }
  expect_failures = [var.capacity_reservation]
}

run "v23_id_format_fails" {
  # expect: Allowed: ids matching ^cr-[0-9a-f]{8,17}$
  command = plan
  variables { capacity_reservation = { preference = "capacity-reservations-only", ids = ["reservation-1"] } }
  expect_failures = [var.capacity_reservation]
}

run "v23_targets_need_preference_fails" {
  # expect: Allowed: ids or resource_group_arns only with preference
  command = plan
  variables { capacity_reservation = { preference = "default", ids = ["cr-0123456789abcdef0"] } }
  expect_failures = [var.capacity_reservation]
}

# --- V24 instance refresh ---------------------------------------------------------------------

run "v24_checkpoints_not_ascending_fail" {
  # expect: instance_refresh.checkpoint_percentages is [50,25,100]
  command = plan
  variables { instance_refresh = { checkpoint_percentages = [50, 25, 100] } }
  expect_failures = [var.instance_refresh]
}

run "v24_checkpoints_not_ending_100_fail" {
  # expect: instance_refresh.checkpoint_percentages is [25,50]
  command = plan
  variables { instance_refresh = { checkpoint_percentages = [25, 50] } }
  expect_failures = [var.instance_refresh]
}

run "v24_percentages_out_of_range_fail" {
  # expect: instance_refresh has min_healthy_percentage 90 and max_healthy_percentage 250
  command = plan
  variables { instance_refresh = { max_healthy_percentage = 250 } }
  expect_failures = [var.instance_refresh]
}

run "v24_healthy_spread_fails" {
  # expect: Allowed: max_healthy_percentage - min_healthy_percentage at most 100
  command = plan
  variables { instance_refresh = { min_healthy_percentage = 50, max_healthy_percentage = 200 } }
  expect_failures = [var.instance_refresh]
}

run "v24_checkpoint_delay_range_fails" {
  # expect: instance_refresh.checkpoint_delay is 172801
  command = plan
  variables { instance_refresh = { checkpoint_percentages = [50, 100], checkpoint_delay = 172801 } }
  expect_failures = [var.instance_refresh]
}

run "v24_checkpoint_delay_negative_fails" {
  # expect: instance_refresh.checkpoint_delay is -1
  command = plan
  variables { instance_refresh = { checkpoint_percentages = [50, 100], checkpoint_delay = -1 } }
  expect_failures = [var.instance_refresh]
}

run "v24_checkpoint_delay_without_percentages_fails" {
  # expect: Allowed: checkpoint_delay only together with checkpoint_percentages
  command = plan
  variables { instance_refresh = { checkpoint_delay = 600 } }
  expect_failures = [var.instance_refresh]
}

run "v24_standby_value_fails" {
  # expect: standby_instances "Detach"
  command = plan
  variables { instance_refresh = { standby_instances = "Detach" } }
  expect_failures = [var.instance_refresh]
}

# --- V25 warm pool ----------------------------------------------------------------------------

run "v25_warm_pool_with_spot_fails" {
  # expect: warm pools do not support Spot Instances
  command = plan
  variables {
    warm_pool = { create = true }
    purchase  = { on_demand_percentage_above_base = 50 }
  }
  expect_failures = [var.warm_pool]
}

run "v25_warm_pool_hibernated_fails" {
  # expect: warm_pool.pool_state is "Hibernated"
  command = plan
  variables { warm_pool = { create = true, pool_state = "Hibernated" } }
  expect_failures = [var.warm_pool]
}

run "v25_warm_pool_min_size_fails" {
  # expect: warm_pool.min_size is -1
  command = plan
  variables { warm_pool = { create = true, min_size = -1 } }
  expect_failures = [var.warm_pool]
}

# --- V26 purchase -----------------------------------------------------------------------------

run "v26_spot_pools_wrong_strategy_fails" {
  # expect: spot_instance_pools (1 to 20) only with spot_allocation_strategy = "lowest-price"
  command = plan
  variables { purchase = { on_demand_percentage_above_base = 0, spot_allocation_strategy = "capacity-optimized", spot_instance_pools = 4 } }
  expect_failures = [var.purchase]
}

run "v26_percentage_out_of_range_fails" {
  # expect: on_demand_percentage_above_base 101
  command = plan
  variables { purchase = { on_demand_percentage_above_base = 101 } }
  expect_failures = [var.purchase]
}

run "v26_strategy_value_fails" {
  # expect: spot_allocation_strategy "cheapest"
  command = plan
  variables { purchase = { spot_allocation_strategy = "cheapest" } }
  expect_failures = [var.purchase]
}

run "v26_type_not_spot_capable_fails" {
  # expect: is not offered as Spot
  command = plan
  variables { purchase = { on_demand_percentage_above_base = 50 } }
  override_data {
    target = data.aws_ec2_instance_type.this
    values = {
      supported_architectures     = ["x86_64"]
      ebs_encryption_support      = "supported"
      supported_root_device_types = ["ebs"]
      supported_usages_classes    = ["on-demand"]
    }
  }
  expect_failures = [data.aws_ec2_instance_type.this]
}

# --- V28 instance profile ---------------------------------------------------------------------

run "v28_existing_role_with_policies_fails" {
  # expect: Allowed: with an existing role, no managed_policy_arns and no inline_policies
  command = plan
  variables { instance_profile = { role_name = "existing-web", managed_policy_arns = { ssm = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore" } } }
  expect_failures = [var.instance_profile]
}

run "v28_existing_role_trust_fails" {
  # expect: does not trust ec2.amazonaws.com
  command = plan
  variables { instance_profile = { role_name = "lambda-role" } }
  override_data {
    target = data.aws_iam_role.existing
    values = {
      arn                = "arn:aws:iam::111122223333:role/lambda-role"
      assume_role_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Principal\":{\"Service\":\"lambda.amazonaws.com\"},\"Action\":\"sts:AssumeRole\"}]}"
      path               = "/"
    }
  }
  expect_failures = [data.aws_iam_role.existing]
}

run "instance_profile_role_arn_fails" {
  # expect: Allowed: null or an IAM role name
  command = plan
  variables { instance_profile = { role_name = "arn:aws:iam::111122223333:role/existing-web" } }
  expect_failures = [var.instance_profile]
}

run "instance_profile_path_fails" {
  # expect: instance_profile.path is "workloads"
  command = plan
  variables { instance_profile = { path = "workloads" } }
  expect_failures = [var.instance_profile]
}

# --- V29 backup -------------------------------------------------------------------------------

run "v29_existing_without_arn_fails" {
  # expect: backup.vault is "existing" with vault_arn null
  command = plan
  variables { backup = { vault = "existing" } }
  expect_failures = [var.backup]
}

run "v29_create_with_arn_fails" {
  # expect: backup.vault is "create" with vault_arn
  command = plan
  variables { backup = { vault_arn = "arn:aws:backup:us-east-1:111122223333:backup-vault:shared-ec2" } }
  expect_failures = [var.backup]
}

run "v29_schedule_fails" {
  # expect: backup.schedule is "rate(1 day)"
  command = plan
  variables { backup = { schedule = "rate(1 day)" } }
  expect_failures = [var.backup]
}

run "v29_retention_fails" {
  # expect: backup.retention_days is 0
  command = plan
  variables { backup = { retention_days = 0 } }
  expect_failures = [var.backup]
}

run "v29_copy_vault_arn_fails" {
  # expect: Allowed: null or a Backup vault ARN
  command = plan
  variables { backup = { copy_to_vault_arn = "arn:aws:s3:::dr-bucket" } }
  expect_failures = [var.backup]
}

# --- V30 public ingress -----------------------------------------------------------------------

run "v30_public_ingress_without_opt_in_fails" {
  # expect: open the instances to the internet
  command = plan
  variables { security_group = { ingress = { ssh = { ip_protocol = "tcp", from_port = 22, to_port = 22, cidr_ipv4 = "0.0.0.0/0" } } } }
  expect_failures = [var.security_group]
}

# --- V31 alarms -------------------------------------------------------------------------------

run "v31_unknown_threshold_key_fails" {
  # expect: alarms.thresholds has unknown keys ["memory_high"]
  command = plan
  variables { alarms = { create = true, thresholds = { memory_high = 80 } } }
  expect_failures = [var.alarms]
}

run "v31_unknown_disabled_key_fails" {
  # expect: alarms.disabled has unknown keys ["memory_high"]
  command = plan
  variables { alarms = { create = true, disabled = ["memory_high"] } }
  expect_failures = [var.alarms]
}

run "v31_group_metric_missing_fails" {
  # expect: does not enable GroupInServiceInstances
  command = plan
  variables {
    alarms = { create = true }
    group  = { group_metrics = ["GroupDesiredCapacity"] }
  }
  expect_failures = [var.alarms]
}

# --- V32 tags ---------------------------------------------------------------------------------

run "v32_too_many_tags_fails" {
  # expect: tags has 47 entries. Allowed: at most 46
  command = plan
  variables {
    tags   = { for index in range(47) : "key${index}" => "value${index}" }
    backup = { create = false }
  }
  expect_failures = [var.tags]
}

run "v32_aws_prefix_fails" {
  # expect: use the reserved aws: prefix
  command = plan
  variables { tags = { "AWS:team" = "core" } }
  expect_failures = [var.tags]
}

run "v32_value_too_long_fails" {
  # expect: are too long
  command = plan
  variables { tags = { Team = join("", [for index in range(26) : "abcdefghij"]) } }
  expect_failures = [var.tags]
}

run "v32_volume_tag_count_with_backup_fails" {
  # expect: the volumes would carry 51 tags
  command = plan
  variables { tags = { for index in range(46) : "key${index}" => "value${index}" } }
  expect_failures = [var.tags]
}
