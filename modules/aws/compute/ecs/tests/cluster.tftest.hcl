variables {
  application = "shop"
  environment = "prod"
  name        = "main"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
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

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_subnet" {
    defaults = { map_public_ip_on_launch = false, availability_zone = "us-east-1a" }
  }

  mock_resource "aws_ecs_cluster" {
    defaults = { id = "arn:aws:ecs:us-east-1:111122223333:cluster/shop-prod-main", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop-prod-main" }
  }

  mock_resource "aws_ecs_capacity_provider" {
    defaults = { arn = "arn:aws:ecs:us-east-1:111122223333:capacity-provider/mocked" }
  }

  mock_resource "aws_ecs_daemon_task_definition" {
    defaults = { arn = "arn:aws:ecs:us-east-1:111122223333:daemon-task-definition/mocked:1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_subnet" {
    defaults = { map_public_ip_on_launch = false, availability_zone = "cn-north-1a" }
  }

  mock_resource "aws_ecs_cluster" {
    defaults = { id = "arn:aws-cn:ecs:cn-north-1:111122223333:cluster/shop-prod-main", arn = "arn:aws-cn:ecs:cn-north-1:111122223333:cluster/shop-prod-main" }
  }

  mock_resource "aws_ecs_capacity_provider" {
    defaults = { arn = "arn:aws-cn:ecs:cn-north-1:111122223333:capacity-provider/mocked" }
  }

  mock_resource "aws_ecs_daemon_task_definition" {
    defaults = { arn = "arn:aws-cn:ecs:cn-north-1:111122223333:daemon-task-definition/mocked:1" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:log-group:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "defaults"

  assert {
    condition     = aws_ecs_cluster.this[0].name == "shop-prod-main" && aws_ecs_cluster.this[0].tags["Name"] == "shop-prod-main" && aws_ecs_cluster.this[0].tags["ManagedBy"] == "Terraform"
    error_message = "The cluster has the base name and the governance tags."
  }

  assert {
    condition     = one(aws_ecs_cluster.this[0].setting).name == "containerInsights" && one(aws_ecs_cluster.this[0].setting).value == "disabled"
    error_message = "Container insights are off, and AWS is told so."
  }

  assert {
    condition     = aws_ecs_cluster.this[0].configuration[0].execute_command_configuration[0].logging == "DEFAULT" && aws_ecs_cluster.this[0].configuration[0].execute_command_configuration[0].kms_key_id == null && length(aws_ecs_cluster.this[0].configuration[0].execute_command_configuration[0].log_configuration) == 0
    error_message = "Shell sessions are not in an own log group."
  }

  assert {
    condition     = aws_ecs_cluster.this[0].configuration[0].managed_storage_configuration[0].fargate_ephemeral_storage_kms_key_id == var.kms_key_arn && aws_ecs_cluster.this[0].configuration[0].managed_storage_configuration[0].kms_key_id == var.kms_key_arn
    error_message = "The storage of Fargate and the volumes of tasks use the key."
  }

  assert {
    condition     = toset(aws_ecs_cluster_capacity_providers.this[0].capacity_providers) == toset(["FARGATE", "FARGATE_SPOT"]) && one(aws_ecs_cluster_capacity_providers.this[0].default_capacity_provider_strategy).capacity_provider == "FARGATE" && one(aws_ecs_cluster_capacity_providers.this[0].default_capacity_provider_strategy).weight == 1 && one(aws_ecs_cluster_capacity_providers.this[0].default_capacity_provider_strategy).base == 0
    error_message = "Fargate is the default."
  }

  assert {
    condition     = length(aws_ecs_cluster.this[0].service_connect_defaults) + length(aws_ecs_capacity_provider.managed) + length(aws_ecs_capacity_provider.own) + length(aws_ecs_daemon.this) + length(aws_iam_instance_profile.servers) + length(module.shell_log_group) + length(module.insights_log_group) + length(module.infrastructure_role) + length(module.server_role) == 0
    error_message = "Nothing optional is there."
  }

  assert {
    condition     = length(local.cluster_alarm_catalog) == 0 && length(local.cluster_alert_patterns) == 0 && local.shell_logs == null
    error_message = "Fargate alone has no alarms and alerts of servers."
  }

  assert {
    condition     = output.id == "arn:aws:ecs:us-east-1:111122223333:cluster/shop-prod-main" && output.arn == output.id && output.name == "shop-prod-main" && output.infrastructure_role_arn == null && length(output.daemon_role_arns) == 0
    error_message = "The outputs name the cluster."
  }

  assert {
    condition     = output.cluster_details.shell_logs == null && output.cluster_details.capacity_providers == tomap({ fargate = { name = "FARGATE", runs_on = "fargate" }, fargate_spot = { name = "FARGATE_SPOT", runs_on = "fargate" } })
    error_message = "The details have both kinds of Fargate."
  }
}

run "aws_key" {
  command   = apply
  state_key = "aws_key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    cluster     = { shell_logs = true }
  }

  assert {
    condition     = length(aws_ecs_cluster.this[0].configuration[0].managed_storage_configuration) == 0 && aws_ecs_cluster.this[0].configuration[0].execute_command_configuration[0].kms_key_id == null && !aws_ecs_cluster.this[0].configuration[0].execute_command_configuration[0].log_configuration[0].cloud_watch_encryption_enabled
    error_message = "Without a key AWS uses its own."
  }

  assert {
    condition     = local.shell_logs.kms_key_arn == null
    error_message = "The shell log has no key."
  }
}

run "cluster_settings_on" {
  command   = apply
  state_key = "settings"

  variables {
    cluster = {
      default_capacity      = { fargate = { base = 1, weight = 1 }, fargate_spot = { weight = 3 } }
      container_insights    = "enhanced"
      shell_logs            = true
      log_retention_in_days = 30
      namespace             = { arn = "arn:aws:servicediscovery:us-east-1:111122223333:namespace/ns-0123456789abcdef" }
    }
  }

  assert {
    condition     = one(aws_ecs_cluster.this[0].setting).value == "enhanced" && aws_ecs_cluster.this[0].service_connect_defaults[0].namespace == "arn:aws:servicediscovery:us-east-1:111122223333:namespace/ns-0123456789abcdef"
    error_message = "Insights and the namespace reach the cluster."
  }

  assert {
    condition     = aws_ecs_cluster.this[0].configuration[0].execute_command_configuration[0].logging == "OVERRIDE" && aws_ecs_cluster.this[0].configuration[0].execute_command_configuration[0].kms_key_id == var.kms_key_arn && aws_ecs_cluster.this[0].configuration[0].execute_command_configuration[0].log_configuration[0].cloud_watch_encryption_enabled && aws_ecs_cluster.this[0].configuration[0].execute_command_configuration[0].log_configuration[0].cloud_watch_log_group_name == "/aws/ecs/shop-prod-main/shell"
    error_message = "Shell sessions go to the encrypted log group."
  }

  assert {
    condition     = module.insights_log_group[0].name == "/aws/ecs/containerinsights/shop-prod-main/performance" && module.insights_log_group[0].kms_key_arn == var.kms_key_arn
    error_message = "The log group of container insights is made first, with the key."
  }

  assert {
    condition     = { for item in aws_ecs_cluster_capacity_providers.this[0].default_capacity_provider_strategy : item.capacity_provider => "${item.weight}/${item.base}" } == { FARGATE = "1/1", FARGATE_SPOT = "3/0" }
    error_message = "Weight and base reach the default."
  }

  assert {
    condition     = output.cluster_details.shell_logs.log_group_arn != null && output.cluster_details.shell_logs.kms_key_arn == var.kms_key_arn
    error_message = "Another call learns the shell log."
  }
}

run "cluster_settings_off" {
  command   = apply
  state_key = "settings"

  assert {
    condition     = one(aws_ecs_cluster.this[0].setting).value == "disabled" && aws_ecs_cluster.this[0].configuration[0].execute_command_configuration[0].logging == "DEFAULT" && length(module.shell_log_group) + length(module.insights_log_group) == 0
    error_message = "Everything goes off again."
  }

  assert {
    condition     = aws_ecs_cluster.this[0].arn == run.cluster_settings_on.arn
    error_message = "The cluster stays."
  }
}

run "basic_insights_without_default" {
  command   = apply
  state_key = "basic_insights_without_default"

  variables {
    cluster = { container_insights = "basic", default_capacity = {} }
  }

  assert {
    condition     = one(aws_ecs_cluster.this[0].setting).value == "enabled" && length(aws_ecs_cluster_capacity_providers.this[0].default_capacity_provider_strategy) == 0
    error_message = "basic is enabled, and there is no default."
  }
}

run "empty_settings" {
  command   = plan
  state_key = "empty_settings"

  variables {
    cluster = { default_capacity = null, container_insights = null, shell_logs = null, log_retention_in_days = null, namespace = null }
  }

  assert {
    condition     = one(aws_ecs_cluster.this[0].setting).value == "disabled" && one(aws_ecs_cluster_capacity_providers.this[0].default_capacity_provider_strategy).capacity_provider == "FARGATE"
    error_message = "null counts as not set."
  }
}

run "managed_servers" {
  command   = apply
  state_key = "servers"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    tags            = { Team = "web" }
  }

  assert {
    condition     = aws_ecs_capacity_provider.managed["general"].name == "shop-prod-main-general" && aws_ecs_capacity_provider.managed["general"].cluster == "shop-prod-main" && aws_ecs_capacity_provider.managed["general"].tags["Team"] == "web" && aws_ecs_capacity_provider.managed["general"].tags["Name"] == "shop-prod-main-general"
    error_message = "The provider belongs to the cluster and has the tags."
  }

  assert {
    condition     = aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].capacity_option_type == "ON_DEMAND" && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].monitoring == "BASIC" && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].storage_configuration[0].storage_size_gib == 30 && length(aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].instance_requirements) == 0 && length(aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].infrastructure_optimization) == 0
    error_message = "By default AWS picks the type, with normal prices, 30 GiB and no extra cost."
  }

  assert {
    condition     = aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].propagate_tags == "CAPACITY_PROVIDER" && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].auto_repair_configuration[0].actions_status == "ENABLED"
    error_message = "Servers get the tags and are repaired."
  }

  assert {
    condition     = length(aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].network_configuration[0].subnets) == 2 && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].network_configuration[0].security_groups == toset(["sg-0a1b2c3d4e5f60001"])
    error_message = "The network reaches the servers."
  }

  assert {
    condition     = contains(aws_ecs_cluster_capacity_providers.this[0].capacity_providers, "shop-prod-main-general")
    error_message = "The provider is attached to the cluster."
  }

  assert {
    condition     = local.capacity_providers["general"].name == "shop-prod-main-general" && local.capacity_providers["general"].runs_on == "managed_servers" && output.cluster_details.capacity_providers["general"].name == "shop-prod-main-general"
    error_message = "Services find the provider by its label."
  }

  assert {
    condition     = local.pass_server_role_statements[0].Action[0] == "iam:PassRole" && local.pass_server_role_statements[0].Resource[0] == module.server_role[0].arn && local.pass_server_role_statements[0].Condition.StringLike["iam:PassedToService"][0] == "ec2.*"
    error_message = "ECS may pass the role of the servers to EC2."
  }

  assert {
    condition     = local.pass_server_role_statements[1].Effect == "Deny" && local.pass_server_role_statements[1].NotResource[0] == module.server_role[0].arn
    error_message = "ECS may pass no other role."
  }

  assert {
    condition     = output.infrastructure_role_arn == module.infrastructure_role[0].arn && aws_iam_instance_profile.servers[0].name == "shop-prod-main-ecs-servers-us-east-1" && aws_iam_instance_profile.servers[0].role == module.server_role[0].name
    error_message = "The roles have the right names."
  }

  assert {
    condition     = toset(keys(local.cluster_alarm_catalog)) == toset(["cluster_cpu", "cluster_memory"]) && keys(local.cluster_alert_patterns) == ["server_unhealthy"]
    error_message = "There are alarms and alerts for servers."
  }
}

run "managed_servers_off" {
  command   = apply
  state_key = "servers"

  assert {
    condition     = length(aws_ecs_capacity_provider.managed) + length(module.infrastructure_role) + length(module.server_role) + length(aws_iam_instance_profile.servers) == 0
    error_message = "The servers and roles go away."
  }

  assert {
    condition     = aws_ecs_cluster.this[0].arn == run.managed_servers.arn
    error_message = "The cluster stays."
  }
}

run "managed_server_fields" {
  command   = apply
  state_key = "managed_server_fields"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = {
      general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], spot = true, vcpus = { min = 2, max = 8 }, memory_gib = { min = 4, max = 32 }, gpus = { max = 2 }, disk_size_gib = 200, idle_seconds = 600, detailed_monitoring = true }
      picked  = { subnet_ids = ["subnet-0a1b2c3d4e5f60003"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], instance_types = ["m7g.*", "t4g.large"], one_zone = true, idle_seconds = -1 }
    }
    managed_server_roles = { infrastructure_policy_arns = ["arn:aws:iam::111122223333:policy/extra"], server_policy_arns = ["arn:aws:iam::111122223333:policy/extra"] }
    cluster              = { default_capacity = { general = { weight = 1 }, picked = { weight = 2 } }, container_insights = "basic" }
  }

  assert {
    condition     = aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].capacity_option_type == "SPOT" && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].monitoring == "DETAILED" && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].storage_configuration[0].storage_size_gib == 200 && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].infrastructure_optimization[0].scale_in_after == 600
    error_message = "Spot, monitoring, disk and idle time reach AWS."
  }

  assert {
    condition     = aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].vcpu_count[0].min == 2 && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].vcpu_count[0].max == 8 && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].memory_mib[0].min == 4096 && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].memory_mib[0].max == 32768
    error_message = "The limits reach AWS, memory in MiB."
  }

  assert {
    condition     = aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].accelerator_types == toset(["gpu"]) && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].accelerator_count[0].min == 1 && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].accelerator_count[0].max == 2 && aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].instance_generations == toset(["current"])
    error_message = "GPUs and new types only."
  }

  assert {
    condition     = aws_ecs_capacity_provider.managed["picked"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].allowed_instance_types == toset(["m7g.*", "t4g.large"]) && aws_ecs_capacity_provider.managed["picked"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].burstable_performance == "included" && aws_ecs_capacity_provider.managed["picked"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].vcpu_count[0].min == 1 && aws_ecs_capacity_provider.managed["picked"].managed_instances_provider[0].instance_launch_template[0].instance_requirements[0].memory_mib[0].max == null
    error_message = "Named types are allowed, also the small burstable ones."
  }

  assert {
    condition     = aws_ecs_capacity_provider.managed["picked"].managed_instances_provider[0].infrastructure_optimization[0].scale_in_after == -1
    error_message = "-1 keeps idle servers."
  }

  assert {
    condition     = toset([for item in aws_ecs_cluster_capacity_providers.this[0].default_capacity_provider_strategy : item.capacity_provider]) == toset(["shop-prod-main-general", "shop-prod-main-picked"])
    error_message = "Labels become names in the default."
  }

  assert {
    condition     = local.cluster_alarm_catalog["cluster_disk"].dimensions == { ClusterName = "shop-prod-main" }
    error_message = "With insights there is an alarm for the disk."
  }
}

run "own_server_roles" {
  command   = apply
  state_key = "own_server_roles"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers      = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    managed_server_roles = { infrastructure_role = { arn = "arn:aws:iam::111122223333:role/ecs-infrastructure" }, server_role = { arn = "arn:aws:iam::111122223333:role/team/ecs-servers" } }
  }

  assert {
    condition     = length(module.infrastructure_role) + length(module.server_role) == 0 && aws_iam_instance_profile.servers[0].role == "ecs-servers"
    error_message = "Own roles are used, also with a path."
  }

  assert {
    condition     = aws_ecs_capacity_provider.managed["general"].managed_instances_provider[0].infrastructure_role_arn == "arn:aws:iam::111122223333:role/ecs-infrastructure" && output.infrastructure_role_arn == "arn:aws:iam::111122223333:role/ecs-infrastructure"
    error_message = "ECS gets the own role."
  }
}

run "own_servers" {
  command   = apply
  state_key = "own"

  variables {
    own_servers = { ec2 = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers" } }
    cluster     = { default_capacity = { ec2 = {} } }
  }

  assert {
    condition     = aws_ecs_capacity_provider.own["ec2"].auto_scaling_group_provider[0].auto_scaling_group_arn == "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers" && aws_ecs_capacity_provider.own["ec2"].auto_scaling_group_provider[0].managed_draining == "ENABLED" && aws_ecs_capacity_provider.own["ec2"].auto_scaling_group_provider[0].managed_termination_protection == "DISABLED" && aws_ecs_capacity_provider.own["ec2"].auto_scaling_group_provider[0].managed_scaling[0].status == "ENABLED" && aws_ecs_capacity_provider.own["ec2"].auto_scaling_group_provider[0].managed_scaling[0].target_capacity == 100 && aws_ecs_capacity_provider.own["ec2"].auto_scaling_group_provider[0].managed_scaling[0].instance_warmup_period == 300
    error_message = "ECS scales and drains the group, with the warmup of AWS and not 0."
  }

  assert {
    condition     = aws_ecs_capacity_provider.own["ec2"].cluster == null && aws_ecs_capacity_provider.own["ec2"].name == "shop-prod-main-ec2"
    error_message = "Own servers have no cluster argument."
  }

  assert {
    condition     = local.capacity_providers["ec2"].runs_on == "own_servers" && length(module.infrastructure_role) == 0
    error_message = "No roles are needed."
  }

  assert {
    condition     = local.cluster_alarm_catalog["ec2_full"].threshold == 100 && local.cluster_alarm_catalog["ec2_full"].dimensions.CapacityProviderName == "shop-prod-main-ec2"
    error_message = "An alarm tells when the group cannot grow."
  }
}

run "own_servers_changed" {
  command   = apply
  state_key = "own"

  variables {
    own_servers = { ec2 = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers", target_percent = 80, warmup_seconds = 60, protect = true } }
  }

  assert {
    condition     = aws_ecs_capacity_provider.own["ec2"].auto_scaling_group_provider[0].managed_termination_protection == "ENABLED" && aws_ecs_capacity_provider.own["ec2"].auto_scaling_group_provider[0].managed_scaling[0].target_capacity == 80 && aws_ecs_capacity_provider.own["ec2"].auto_scaling_group_provider[0].managed_scaling[0].instance_warmup_period == 60
    error_message = "The settings change in place."
  }
}

run "other_group_is_refused" {
  command   = plan
  state_key = "own"

  variables {
    own_servers = { ec2 = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers-b" } }
  }

  expect_failures = [aws_ecs_capacity_provider.own["ec2"]]
}

run "daemon_defaults" {
  command   = apply
  state_key = "daemon"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "public.ecr.aws/docker/library/busybox:stable" } }
  }

  assert {
    condition     = aws_ecs_daemon_task_definition.this["agent"].family == "shop-prod-main-agent" && aws_ecs_daemon_task_definition.this["agent"].cpu == "256" && aws_ecs_daemon_task_definition.this["agent"].memory == "512" && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].cpu == 256 && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].memory == 512 && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].essential && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].readonly_root_filesystem && !aws_ecs_daemon_task_definition.this["agent"].container_definition[0].privileged && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].command == null
    error_message = "A daemon is small, and cannot change its files or the server."
  }

  assert {
    condition     = aws_ecs_daemon_task_definition.this["agent"].container_definition[0].log_configuration[0].log_driver == "awslogs" && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].log_configuration[0].options["awslogs-group"] == "/aws/ecs/shop-prod-main/daemon-agent" && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].log_configuration[0].options["awslogs-region"] == "us-east-1"
    error_message = "It writes to its own log group."
  }

  assert {
    condition     = aws_ecs_daemon.this["agent"].name == "shop-prod-main-agent" && length(aws_ecs_daemon.this["agent"].capacity_provider_arns) == 1 && aws_ecs_daemon.this["agent"].propagate_tags == "DAEMON" && aws_ecs_daemon.this["agent"].enable_ecs_managed_tags && aws_ecs_daemon.this["agent"].deployment_configuration[0].drain_percent == 25 && length(aws_ecs_daemon.this["agent"].deployment_configuration[0].alarms) == 0
    error_message = "It runs on all managed servers."
  }

  assert {
    condition     = jsonencode([for statement in local.daemon_execution_statements["agent"] : statement.Sid]) == jsonencode(["WriteLogs", "SignInToImages"]) && local.daemon_execution_statements["agent"][0].Resource[0] == "arn:aws:logs:us-east-1:111122223333:log-group:/aws/ecs/shop-prod-main/daemon-agent:*"
    error_message = "The start role may only write this log and sign in to image repositories."
  }

  assert {
    condition     = local.task_trust["ecs-tasks.amazonaws.com"].source_accounts[0] == "111122223333" && local.task_trust["ecs-tasks.amazonaws.com"].source_arns[0] == "arn:aws:ecs:us-east-1:111122223333:*"
    error_message = "Only ECS in this account may use the roles."
  }

  assert {
    condition     = output.daemon_role_arns["agent"] == module.daemon_role["agent"].arn && toset(keys(local.cluster_alert_patterns)) == toset(["server_unhealthy", "daemon_not_started", "daemon_rollback"]) && local.cluster_alarm_catalog["agent_daemon_memory"].dimensions.ServiceName == "daemon:shop-prod-main-agent"
    error_message = "Role, alerts and alarm are there."
  }
}

run "daemon_fields" {
  command   = apply
  state_key = "daemon"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = {
      general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
      spare   = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], one_zone = true }
    }
    daemons = {
      agent = {
        image                 = "444455556666.dkr.ecr.eu-west-1.amazonaws.com/tools/agent:1.2"
        servers               = ["spare"]
        vcpus                 = 0.5
        memory_mib            = 1024
        command               = ["run", "--all"]
        environment_variables = { MODE = "full" }
        secrets               = { API_KEY = "arn:aws:secretsmanager:us-east-1:111122223333:secret:agent-AbCdEf:key::", LICENSE = "arn:aws:ssm:us-east-1:111122223333:parameter/agent/license" }
        secrets_kms_key_arns  = ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]
        health_check          = { command = ["/bin/check"] }
        user                  = "1000"
        read_only             = false
        capabilities          = ["SYS_PTRACE", "NET_ADMIN"]
        drop_capabilities     = ["NET_RAW", "MKNOD"]
        temp_folders          = { "/tmp" = 64 }
        limits                = { nofile = { soft = 1024, hard = 4096 } }
        stop_timeout_seconds  = 90
        restart               = { after_seconds = 120, ignored_exit_codes = [3] }
        host_folders          = { logs = { host_path = "/var/log", path = "/host/log" } }
        drain_percent         = 50
        wait_minutes          = 5
        alarm_names           = ["agent-errors"]
        managed_policy_arns   = ["arn:aws:iam::111122223333:policy/extra"]
        inline_policies       = { metrics = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
        execution_policy_arns = ["arn:aws:iam::111122223333:policy/extra"]
        logs                  = { retention_in_days = 14 }
      }
    }
  }

  assert {
    condition     = aws_ecs_daemon_task_definition.this["agent"].container_definition[0].command[1] == "--all" && one(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].environment).name == "MODE" && one(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].environment).value == "full" && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].user == "1000" && !aws_ecs_daemon_task_definition.this["agent"].container_definition[0].readonly_root_filesystem
    error_message = "Command, variables and user reach the container."
  }

  assert {
    condition     = { for item in aws_ecs_daemon_task_definition.this["agent"].container_definition[0].secret : item.name => item.value_from } == { API_KEY = "arn:aws:secretsmanager:us-east-1:111122223333:secret:agent-AbCdEf:key::", LICENSE = "arn:aws:ssm:us-east-1:111122223333:parameter/agent/license" }
    error_message = "Secrets are only ARNs."
  }

  assert {
    condition     = aws_ecs_daemon_task_definition.this["agent"].container_definition[0].health_check[0].command[0] == "CMD" && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].health_check[0].command[1] == "/bin/check" && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].health_check[0].interval == 30 && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].health_check[0].timeout == 5 && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].health_check[0].retries == 3 && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].health_check[0].start_period == 30
    error_message = "The health check gets CMD in front."
  }

  assert {
    condition     = aws_ecs_daemon_task_definition.this["agent"].container_definition[0].linux_parameters[0].capabilities[0].add[0] == "NET_ADMIN" && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].linux_parameters[0].capabilities[0].add[1] == "SYS_PTRACE" && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].mount_point[0].source_volume == "logs" && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].mount_point[0].container_path == "/host/log" && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].mount_point[0].read_only && one(aws_ecs_daemon_task_definition.this["agent"].volume).host[0].source_path == "/var/log"
    error_message = "Rights and folders of the server reach the container."
  }

  assert {
    condition     = jsonencode(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].linux_parameters[0].capabilities[0].drop) == jsonencode(["MKNOD", "NET_RAW"]) && one(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].linux_parameters[0].tmpfs).container_path == "/tmp" && one(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].linux_parameters[0].tmpfs).size == 64 && one(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].ulimit).name == "nofile" && one(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].ulimit).soft_limit == 1024 && one(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].ulimit).hard_limit == 4096
    error_message = "Dropped rights, folders in memory and limits reach the container."
  }

  assert {
    condition     = aws_ecs_daemon_task_definition.this["agent"].container_definition[0].stop_timeout == 90 && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].restart_policy[0].enabled && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].restart_policy[0].restart_attempt_period == 120 && jsonencode(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].restart_policy[0].ignored_exit_codes) == jsonencode([3])
    error_message = "The agent gets time to stop, and starts again by itself."
  }

  assert {
    condition     = aws_ecs_daemon.this["agent"].deployment_configuration[0].drain_percent == 50 && aws_ecs_daemon.this["agent"].deployment_configuration[0].bake_time_in_minutes == 5 && aws_ecs_daemon.this["agent"].deployment_configuration[0].alarms[0].alarm_names[0] == "agent-errors" && aws_ecs_daemon.this["agent"].deployment_configuration[0].alarms[0].enable && join(",", local.daemon_servers["agent"]) == "spare"
    error_message = "Updates and servers are as asked."
  }

  assert {
    condition     = { for statement in local.daemon_execution_statements["agent"] : statement.Sid => join(",", statement.Resource) } == { WriteLogs = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/ecs/shop-prod-main/daemon-agent:*", SignInToImages = "*", PullImages = "arn:aws:ecr:eu-west-1:444455556666:repository/tools/agent", ReadSecrets = "arn:aws:secretsmanager:us-east-1:111122223333:secret:agent-AbCdEf", ReadParameters = "arn:aws:ssm:us-east-1:111122223333:parameter/agent/license", DecryptSecrets = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111,arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" }
    error_message = "The start role may read exactly this image, these secrets and keys."
  }
}

run "daemon_without_logs_own_roles" {
  command   = apply
  state_key = "daemon"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", privileged = true, logs = { create = false }, role = { arn = "arn:aws:iam::111122223333:role/agent" }, execution_role = { arn = "arn:aws:iam::111122223333:role/start" }, health_check = { command = ["CMD-SHELL", "true"] } } }
  }

  assert {
    condition     = length(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].log_configuration) == 0 && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].privileged && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].health_check[0].command[0] == "CMD-SHELL" && aws_ecs_daemon_task_definition.this["agent"].task_role_arn == "arn:aws:iam::111122223333:role/agent" && aws_ecs_daemon_task_definition.this["agent"].execution_role_arn == "arn:aws:iam::111122223333:role/start"
    error_message = "Own roles, no log and full rights."
  }

  assert {
    condition     = length(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].linux_parameters) + length(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].restart_policy) + length(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].ulimit) == 0 && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].stop_timeout == null
    error_message = "Without these fields AWS decides."
  }

  assert {
    condition     = length(module.daemon_role) + length(module.daemon_execution_role) + length(module.daemon_log_group) == 0 && length(local.daemon_execution_statements["agent"]) == 1
    error_message = "The module makes no roles and no log group."
  }
}

run "daemon_off" {
  command   = apply
  state_key = "daemon"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  assert {
    condition     = length(aws_ecs_daemon.this) + length(aws_ecs_daemon_task_definition.this) == 0 && length(aws_ecs_capacity_provider.managed) == 1
    error_message = "The daemon goes, the servers stay."
  }
}

run "spot_cannot_change" {
  command   = plan
  state_key = "daemon"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], spot = true } }
  }

  expect_failures = [aws_ecs_capacity_provider.managed["general"]]
}

run "one_zone_is_refused" {
  command   = plan
  state_key = "one_zone_is_refused"

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [aws_ecs_capacity_provider.managed["general"]]
}

run "public_subnet_is_refused" {
  command   = plan
  state_key = "public_subnet_is_refused"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = true }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [aws_ecs_capacity_provider.managed["general"]]
}

run "public_subnet_by_choice" {
  command   = plan
  state_key = "public_subnet_by_choice"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = true }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], public_ips = true } }
  }

  assert {
    condition     = aws_ecs_capacity_provider.managed["general"].name == "shop-prod-main-general"
    error_message = "Public addresses are possible by choice."
  }
}

run "existing_cluster" {
  command   = apply
  state_key = "existing_cluster"

  variables {
    existing_cluster = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared" }
    cluster_details = {
      capacity_providers = { fargate = { name = "FARGATE", runs_on = "fargate" }, general = { name = "platform-prod-shared-general", runs_on = "managed_servers" } }
      shell_logs         = { log_group_arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/ecs/platform-prod-shared/shell", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
    }
  }

  assert {
    condition     = length(aws_ecs_cluster.this) + length(aws_ecs_cluster_capacity_providers.this) == 0
    error_message = "No cluster is made or changed."
  }

  assert {
    condition     = local.cluster == { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared", id = "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared", name = "platform-prod-shared" } && output.arn == "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared" && output.name == "platform-prod-shared"
    error_message = "The name comes from the ARN."
  }

  assert {
    condition     = local.capacity_providers["general"].name == "platform-prod-shared-general" && local.capacity_providers["fargate_spot"].name == "FARGATE_SPOT" && local.shell_logs.kms_key_arn == var.kms_key_arn
    error_message = "Services know its servers and shell log."
  }
}

run "existing_cluster_alone" {
  command   = plan
  state_key = "existing_cluster_alone"

  variables {
    existing_cluster = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared" }
  }

  assert {
    condition     = local.shell_logs == null && length(local.capacity_providers) == 2
    error_message = "Fargate works without details."
  }
}

run "other_partition" {
  command   = apply
  state_key = "other_partition"

  providers = { aws = aws.china }

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "cn-north-1b", map_public_ip_on_launch = false }
  }

  variables {
    kms_key_arn     = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], one_zone = true, instance_types = ["m7g.large"] } }
    daemons         = { agent = { image = "111122223333.dkr.ecr.cn-north-1.amazonaws.com.cn/agent:1" } }
  }

  assert {
    condition     = local.daemon_execution_statements["agent"][2].Resource[0] == "arn:aws-cn:ecr:cn-north-1:111122223333:repository/agent" && startswith(output.arn, "arn:aws-cn:")
    error_message = "ARNs fit the partition."
  }
}

run "refuses_cluster_arn_shape" {
  command   = plan
  state_key = "refuses_cluster_arn_shape"

  variables {
    existing_cluster = { arn = "platform" }
  }

  expect_failures = [var.existing_cluster]
}

run "refuses_cluster_arn_with_settings" {
  command   = plan
  state_key = "refuses_cluster_arn_with_settings"

  variables {
    existing_cluster = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared" }
    cluster          = { shell_logs = true }
  }

  expect_failures = [var.cluster]
}

run "refuses_cluster_arn_with_own_servers" {
  command   = plan
  state_key = "refuses_cluster_arn_with_own_servers"

  variables {
    existing_cluster = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared" }
    own_servers      = { ec2 = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers" } }
  }

  expect_failures = [var.own_servers]
}

run "refuses_cluster_arn_with_managed_servers" {
  command   = plan
  state_key = "refuses_cluster_arn_with_managed_servers"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    existing_cluster = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared" }
    managed_servers  = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_details_kind" {
  command   = plan
  state_key = "refuses_details_kind"

  variables {
    existing_cluster = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared" }
    cluster_details  = { capacity_providers = { a = { name = "a", runs_on = "ec2" } } }
  }

  expect_failures = [var.cluster_details]
}

run "refuses_details_shell_log" {
  command   = plan
  state_key = "refuses_details_shell_log"

  variables {
    existing_cluster = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared" }
    cluster_details  = { shell_logs = { log_group_arn = "x" } }
  }

  expect_failures = [var.cluster_details]
}

run "refuses_details_without_arn" {
  command   = plan
  state_key = "refuses_details_without_arn"

  variables {
    cluster_details = { capacity_providers = { a = { name = "a", runs_on = "own_servers" } } }
  }

  expect_failures = [var.cluster_details]
}

run "refuses_default_mixed" {
  command   = plan
  state_key = "refuses_default_mixed"

  variables {
    cluster     = { default_capacity = { fargate = {}, ec2 = {} } }
    own_servers = { ec2 = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers" } }
  }

  expect_failures = [aws_ecs_cluster_capacity_providers.this]
}

run "refuses_default_unknown_label" {
  command   = plan
  state_key = "refuses_default_unknown_label"

  variables {
    cluster = { default_capacity = { nothing = {} } }
  }

  expect_failures = [aws_ecs_cluster_capacity_providers.this]
}

run "refuses_default_weight_zero" {
  command   = plan
  state_key = "refuses_default_weight_zero"

  variables {
    cluster = { default_capacity = { fargate = { weight = 0 } } }
  }

  expect_failures = [var.cluster]
}

run "refuses_default_two_bases" {
  command   = plan
  state_key = "refuses_default_two_bases"

  variables {
    cluster = { default_capacity = { fargate = { base = 1 }, fargate_spot = { base = 1 } } }
  }

  expect_failures = [var.cluster]
}

run "refuses_default_weight_range" {
  command   = plan
  state_key = "refuses_default_weight_range"

  variables {
    cluster = { default_capacity = { fargate = { weight = 1001 } } }
  }

  expect_failures = [var.cluster]
}

run "refuses_insights_word" {
  command   = plan
  state_key = "refuses_insights_word"

  variables {
    cluster = { container_insights = "enabled" }
  }

  expect_failures = [var.cluster]
}

run "refuses_cluster_retention" {
  command   = plan
  state_key = "refuses_cluster_retention"

  variables {
    cluster = { log_retention_in_days = 4 }
  }

  expect_failures = [var.cluster]
}

run "refuses_namespace_shape" {
  command   = plan
  state_key = "refuses_namespace_shape"

  variables {
    cluster = { namespace = { arn = "shop.local" } }
  }

  expect_failures = [var.cluster]
}

run "refuses_servers_label" {
  command   = plan
  state_key = "refuses_servers_label"

  variables {
    managed_servers = { fargate_spot = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_servers_two_subnets" {
  command   = plan
  state_key = "refuses_servers_two_subnets"

  variables {
    managed_servers = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_servers_no_security_group" {
  command   = plan
  state_key = "refuses_servers_no_security_group"

  variables {
    managed_servers = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = [] } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_servers_limits" {
  command   = plan
  state_key = "refuses_servers_limits"

  variables {
    managed_servers = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], vcpus = { min = 8, max = 4 } } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_servers_types" {
  command   = plan
  state_key = "refuses_servers_types"

  variables {
    managed_servers = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], instance_types = ["large"] } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_servers_disk" {
  command   = plan
  state_key = "refuses_servers_disk"

  variables {
    managed_servers = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], disk_size_gib = 9 } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_servers_idle" {
  command   = plan
  state_key = "refuses_servers_idle"

  variables {
    managed_servers = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], idle_seconds = 3601 } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_servers_same_label" {
  command   = plan
  state_key = "refuses_servers_same_label"

  variables {
    managed_servers = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    own_servers     = { a = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers" } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_servers_too_many" {
  command   = plan
  state_key = "refuses_servers_too_many"

  variables {
    own_servers = { for index in range(19) : "a${index}" => { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers" } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_servers_reserved_name" {
  command   = plan
  state_key = "refuses_servers_reserved_name"

  variables {
    application     = "ecs-shop"
    managed_servers = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_servers_tag_keys" {
  command   = plan
  state_key = "refuses_servers_tag_keys"

  variables {
    tags            = { "cost/centre" = "1" }
    managed_servers = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
  }

  expect_failures = [var.managed_servers]
}

run "refuses_roles_arn" {
  command   = plan
  state_key = "refuses_roles_arn"

  variables {
    managed_servers      = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    managed_server_roles = { server_role = { arn = "servers" } }
  }

  expect_failures = [var.managed_server_roles]
}

run "refuses_roles_policy_arn" {
  command   = plan
  state_key = "refuses_roles_policy_arn"

  variables {
    managed_servers      = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    managed_server_roles = { server_policy_arns = ["policy"] }
  }

  expect_failures = [var.managed_server_roles]
}

run "refuses_roles_policy_for_own" {
  command   = plan
  state_key = "refuses_roles_policy_for_own"

  variables {
    managed_servers      = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    managed_server_roles = { server_role = { arn = "arn:aws:iam::111122223333:role/a" }, server_policy_arns = ["arn:aws:iam::111122223333:policy/extra"] }
  }

  expect_failures = [var.managed_server_roles]
}

run "refuses_roles_without_servers" {
  command   = plan
  state_key = "refuses_roles_without_servers"

  variables {
    managed_server_roles = { server_policy_arns = ["arn:aws:iam::111122223333:policy/extra"] }
  }

  expect_failures = [var.managed_server_roles]
}

run "refuses_own_label" {
  command   = plan
  state_key = "refuses_own_label"

  variables {
    own_servers = { EC2 = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers" } }
  }

  expect_failures = [var.own_servers]
}

run "refuses_own_arn" {
  command   = plan
  state_key = "refuses_own_arn"

  variables {
    own_servers = { a = { auto_scaling_group_arn = "group" } }
  }

  expect_failures = [var.own_servers]
}

run "refuses_own_target" {
  command   = plan
  state_key = "refuses_own_target"

  variables {
    own_servers = { a = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers", target_percent = 0 } }
  }

  expect_failures = [var.own_servers]
}

run "refuses_daemon_image" {
  command   = plan
  state_key = "refuses_daemon_image"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "a b" } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_servers" {
  command   = plan
  state_key = "refuses_daemon_servers"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", servers = ["other"] } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_size" {
  command   = plan
  state_key = "refuses_daemon_size"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", vcpus = 0.0625 } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_names" {
  command   = plan
  state_key = "refuses_daemon_names"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", environment_variables = { "a b" = "1" } } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_secret" {
  command   = plan
  state_key = "refuses_daemon_secret"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", secrets = { A = "password" } } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_keys" {
  command   = plan
  state_key = "refuses_daemon_keys"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", secrets_kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_health" {
  command   = plan
  state_key = "refuses_daemon_health"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", health_check = { command = [] } } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_capabilities" {
  command   = plan
  state_key = "refuses_daemon_capabilities"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", capabilities = ["CAP_NET_ADMIN"] } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_folders" {
  command   = plan
  state_key = "refuses_daemon_folders"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", host_folders = { a = { host_path = "var", path = "/a" } } } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_update" {
  command   = plan
  state_key = "refuses_daemon_update"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", drain_percent = 0 } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_policies" {
  command   = plan
  state_key = "refuses_daemon_policies"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", managed_policy_arns = ["policy"] } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_own_role" {
  command   = plan
  state_key = "refuses_daemon_own_role"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", role = { arn = "arn:aws:iam::111122223333:role/a" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/extra"] } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_retention" {
  command   = plan
  state_key = "refuses_daemon_retention"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", logs = { retention_in_days = 2 } } }
  }

  expect_failures = [var.daemons]
}

run "refuses_cluster_arn_with_daemons" {
  command   = plan
  state_key = "refuses_cluster_arn_with_daemons"

  variables {
    existing_cluster = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/platform-prod-shared" }
    daemons          = { agent = { image = "agent:1" } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_label" {
  command   = plan
  state_key = "refuses_daemon_label"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { Agent = { image = "agent:1" } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_without_servers" {
  command   = plan
  state_key = "refuses_daemon_without_servers"

  variables {
    daemons = { agent = { image = "agent:1" } }
  }

  expect_failures = [var.daemons]
}

run "daemon_fields_alone" {
  command   = plan
  state_key = "daemon_fields_alone"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", temp_folders = { "/tmp" = 32 }, restart = {} } }
  }

  assert {
    condition     = length(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].linux_parameters[0].capabilities) == 0 && one(aws_ecs_daemon_task_definition.this["agent"].container_definition[0].linux_parameters[0].tmpfs).size == 32 && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].restart_policy[0].restart_attempt_period == 300 && aws_ecs_daemon_task_definition.this["agent"].container_definition[0].restart_policy[0].ignored_exit_codes == null
    error_message = "Each field must work alone, with the times of AWS."
  }
}

run "refuses_daemon_drop" {
  command   = plan
  state_key = "refuses_daemon_drop"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", capabilities = ["NET_RAW"], drop_capabilities = ["NET_RAW"] } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_temp_folders" {
  command   = plan
  state_key = "refuses_daemon_temp_folders"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", temp_folders = { "tmp" = 64 } } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_limits" {
  command   = plan
  state_key = "refuses_daemon_limits"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", limits = { nofile = { soft = 2, hard = 1 } } } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_stop" {
  command   = plan
  state_key = "refuses_daemon_stop"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", stop_timeout_seconds = 1 } }
  }

  expect_failures = [var.daemons]
}

run "refuses_daemon_restart" {
  command   = plan
  state_key = "refuses_daemon_restart"

  override_data {
    target = data.aws_subnet.servers["general:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    managed_servers = { general = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    daemons         = { agent = { image = "agent:1", restart = { after_seconds = 10 } } }
  }

  expect_failures = [var.daemons]
}
