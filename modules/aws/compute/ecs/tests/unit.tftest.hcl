variables {
  application = "shop"
  environment = "prod"
  name        = "main"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  network = {
    subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
    security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  }

  services = {
    web = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0", port = 8080 }
  }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_subnet" {
    defaults = { map_public_ip_on_launch = false }
  }

  mock_resource "aws_ecs_cluster" {
    defaults = { id = "arn:aws:ecs:us-east-1:111122223333:cluster/shop-prod-main", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/shop-prod-main" }
  }

  mock_resource "aws_ecs_task_definition" {
    defaults = { arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/mocked:1" }
  }

  mock_resource "aws_ecs_capacity_provider" {
    defaults = { arn = "arn:aws:ecs:us-east-1:111122223333:capacity-provider/mocked" }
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

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_subnet" {
    defaults = { map_public_ip_on_launch = false }
  }

  mock_resource "aws_ecs_cluster" {
    defaults = { id = "arn:aws-cn:ecs:cn-north-1:111122223333:cluster/shop-prod-main", arn = "arn:aws-cn:ecs:cn-north-1:111122223333:cluster/shop-prod-main" }
  }

  mock_resource "aws_ecs_task_definition" {
    defaults = { arn = "arn:aws-cn:ecs:cn-north-1:111122223333:task-definition/mocked:1" }
  }

  mock_resource "aws_ecs_capacity_provider" {
    defaults = { arn = "arn:aws-cn:ecs:cn-north-1:111122223333:capacity-provider/mocked" }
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

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-cn:cloudwatch:cn-north-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "defaults"

  assert {
    condition     = aws_ecs_service.terraform["web"].name == "shop-prod-main-web" && aws_ecs_service.terraform["web"].scheduling_strategy == "REPLICA" && aws_ecs_service.terraform["web"].desired_count == 1
    error_message = "The service has the base name and the label, and starts one copy."
  }

  assert {
    condition     = one(aws_ecs_service.terraform["web"].capacity_provider_strategy).capacity_provider == "FARGATE" && one(aws_ecs_service.terraform["web"].capacity_provider_strategy).weight == 1 && aws_ecs_service.terraform["web"].force_new_deployment
    error_message = "It runs on Fargate, and capacity can change later."
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].deployment_configuration[0].strategy == "ROLLING" && aws_ecs_service.terraform["web"].deployment_minimum_healthy_percent == 100 && aws_ecs_service.terraform["web"].deployment_maximum_percent == 200 && aws_ecs_service.terraform["web"].deployment_circuit_breaker[0].enable && aws_ecs_service.terraform["web"].deployment_circuit_breaker[0].rollback && length(aws_ecs_service.terraform["web"].alarms) == 0
    error_message = "A rolling release goes back when it fails."
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].availability_zone_rebalancing == "ENABLED" && aws_ecs_service.terraform["web"].propagate_tags == "SERVICE" && aws_ecs_service.terraform["web"].enable_ecs_managed_tags && !aws_ecs_service.terraform["web"].enable_execute_command && !aws_ecs_service.terraform["web"].wait_for_steady_state && aws_ecs_service.terraform["web"].health_check_grace_period_seconds == null
    error_message = "Zones are balanced, copies get the tags, and no shell is open."
  }

  assert {
    condition     = !aws_ecs_service.terraform["web"].network_configuration[0].assign_public_ip && aws_ecs_service.terraform["web"].network_configuration[0].security_groups == toset(["sg-0a1b2c3d4e5f60001"]) && length(aws_ecs_service.terraform["web"].network_configuration[0].subnets) == 2
    error_message = "The shared network is used, without a public address."
  }

  assert {
    condition     = length(aws_ecs_service.terraform["web"].load_balancer) + length(aws_ecs_service.terraform["web"].service_connect_configuration) + length(aws_ecs_service.terraform["web"].vpc_lattice_configurations) + length(aws_ecs_service.terraform["web"].service_registries) + length(aws_ecs_service.terraform["web"].volume_configuration) == 0
    error_message = "Nothing optional is there."
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].tags["Name"] == "shop-prod-main-web" && aws_ecs_service.terraform["web"].tags["Application"] == "shop" && aws_ecs_service.terraform["web"].tags["Environment"] == "prod" && aws_ecs_service.terraform["web"].tags["ManagedBy"] == "Terraform"
    error_message = "The governance tags are there."
  }

  assert {
    condition     = aws_ecs_task_definition.this["web"].cpu == "256" && aws_ecs_task_definition.this["web"].memory == "512" && aws_ecs_task_definition.this["web"].network_mode == "awsvpc" && aws_ecs_task_definition.this["web"].requires_compatibilities == toset(["FARGATE"]) && aws_ecs_task_definition.this["web"].runtime_platform[0].cpu_architecture == "ARM64" && aws_ecs_task_definition.this["web"].runtime_platform[0].operating_system_family == "LINUX" && aws_ecs_task_definition.this["web"].skip_destroy && length(aws_ecs_task_definition.this["web"].ephemeral_storage) == 0
    error_message = "The smallest size on ARM, and old versions stay."
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].readonlyRootFilesystem && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].essential && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].portMappings[0].containerPort == 8080 && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].portMappings[0].name == "port-8080-tcp" && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].logConfiguration.options["awslogs-group"] == "/aws/ecs/shop-prod-main/web" && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].logConfiguration.options["awslogs-stream-prefix"] == "app"
    error_message = "The container has its port and logs, and a read-only disk."
  }

  assert {
    condition     = !can(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].command) && !can(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].healthCheck) && !can(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].linuxParameters) && !can(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].user)
    error_message = "Fields that are not set are not sent."
  }

  assert {
    condition     = module.log_group["web"].name == "/aws/ecs/shop-prod-main/web" && jsonencode(keys(module.role)) == jsonencode(["web"]) && jsonencode(keys(module.execution_role)) == jsonencode(["web"]) && length(module.service_infrastructure_role) + length(module.deployer_role) == 0
    error_message = "An own log group and two roles for the service."
  }

  assert {
    condition     = module.role["web"].name == "shop-prod-main-web-ecs-app-us-east-1" && module.execution_role["web"].name == "shop-prod-main-web-ecs-start-us-east-1"
    error_message = "The roles have their names."
  }

  assert {
    condition     = jsonencode([for statement in local.execution_statements["web"] : statement.Sid]) == jsonencode(["WriteLogs", "SignInToImages", "PullImages"]) && local.execution_statements["web"][2].Resource[0] == "arn:aws:ecr:us-east-1:111122223333:repository/shop/web" && length(local.task_statements["web"]) == 0
    error_message = "The role that starts containers may only write these logs and pull this image. The app may do nothing."
  }

  assert {
    condition     = jsonencode(local.task_trust["ecs-tasks.amazonaws.com"].source_arns) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:*"]) && jsonencode(local.task_trust["ecs-tasks.amazonaws.com"].source_accounts) == jsonencode(["111122223333"])
    error_message = "Only tasks of this account and Region take the roles."
  }

  assert {
    condition     = aws_appautoscaling_target.fixed_limits["web"].min_capacity == 1 && aws_appautoscaling_target.fixed_limits["web"].max_capacity == 1 && aws_appautoscaling_target.fixed_limits["web"].resource_id == "service/shop-prod-main/shop-prod-main-web" && length(aws_appautoscaling_target.scheduled) == 0
    error_message = "The number of copies is fixed by its limits."
  }

  assert {
    condition     = length(aws_appautoscaling_policy.cpu) + length(aws_appautoscaling_policy.memory) + length(aws_appautoscaling_policy.requests) + length(aws_appautoscaling_policy.queue) + length(aws_appautoscaling_policy.forecast) + length(aws_appautoscaling_scheduled_action.this) + length(output.alarm_arns) + length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "No scaling, alarms and alerts."
  }

  assert {
    condition     = output.service_arns["web"] == aws_ecs_service.terraform["web"].arn && output.service_names["web"] == "shop-prod-main-web" && output.role_arns["web"] == "arn:aws:iam::111122223333:role/mocked" && output.execution_role_arns["web"] == "arn:aws:iam::111122223333:role/mocked" && output.task_definition_arns["web"] == "arn:aws:ecs:us-east-1:111122223333:task-definition/mocked:1" && output.log_group_names["web"] == "/aws/ecs/shop-prod-main/web" && length(output.release_role_arns) + length(output.deployer_role_arns) == 0
    error_message = "The outputs have the values."
  }
}

run "second_service" {
  command   = apply
  state_key = "defaults"

  variables {
    services = {
      web    = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0", port = 8080 }
      worker = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0", copies = { min = 1 }, network = { security_group_ids = ["sg-0a1b2c3d4e5f60009"] }, tags = { Team = "orders" } }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].arn == run.defaults.service_arns["web"] && aws_ecs_service.terraform["web"].desired_count == 1 && aws_ecs_service.terraform["web"].network_configuration[0].security_groups == toset(["sg-0a1b2c3d4e5f60001"])
    error_message = "The first service stays as it is."
  }

  assert {
    condition     = aws_ecs_service.terraform["worker"].desired_count == 1 && aws_ecs_service.terraform["worker"].network_configuration[0].security_groups == toset(["sg-0a1b2c3d4e5f60009"]) && length(aws_ecs_service.terraform["worker"].network_configuration[0].subnets) == 2 && aws_ecs_service.terraform["worker"].tags["Team"] == "orders" && !can(aws_ecs_service.terraform["web"].tags["Team"])
    error_message = "The second service has its own security group and tags, and the shared subnets."
  }

  assert {
    condition     = !can(jsondecode(aws_ecs_task_definition.this["worker"].container_definitions)[0].portMappings[0])
    error_message = "A worker has no port."
  }
}

run "no_services" {
  command   = apply
  state_key = "defaults"

  variables {
    services = {}
    network  = null
  }

  assert {
    condition     = length(aws_ecs_service.terraform) + length(aws_ecs_task_definition.this) + length(module.log_group) + length(module.role) + length(data.aws_subnet.service) == 0 && length(aws_ecs_cluster.this) == 1
    error_message = "Only the cluster is left."
  }
}

run "null_fields" {
  command   = apply
  state_key = "null_fields"

  variables {
    tags = {}
    services = {
      web = {
        image           = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port            = null
        command         = null
        sidecars        = null
        capacity        = null
        release         = null
        copies          = null
        scaling         = null
        network         = null
        load_balancers  = null
        service_connect = null
        cloud_map       = null
        role            = null
        deployer        = null
        logs            = null
        tags            = null
        volumes         = null
        placement       = null
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].desired_count == 1 && aws_ecs_service.terraform["web"].deployment_configuration[0].strategy == "ROLLING" && length(module.log_group) == 1
    error_message = "Fields with null count as not set."
  }
}

run "container_fields" {
  command   = apply
  state_key = "fields"

  variables {
    services = {
      web = {
        image                 = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        vcpus                 = 1
        memory_mib            = 2048
        ephemeral_storage_gib = 50
        command               = ["serve"]
        entry_point           = ["/bin/app"]
        working_directory     = "/app"
        user                  = "1000:1000"
        environment_variables = { LEVEL = "info" }
        secrets               = { LOGIN = "arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf:password::", TOKEN = "arn:aws:ssm:us-east-1:111122223333:parameter/token" }
        secrets_kms_key_arns  = ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]
        stop_timeout_seconds  = 60
        port                  = 8080
        ports                 = { "9090" = { app_protocol = "grpc" }, "5353" = { protocol = "udp" } }
        health_check          = { command = ["CMD-SHELL", "true"], retries = 5 }
        mounts                = { tmp = { path = "/tmp" }, files = { path = "/files", read_only = true }, disk = { path = "/data" } }
        limits                = { nofile = { soft = 1024, hard = 4096 } }
        depends_on            = { setup = "succeeded", proxy = "healthy" }
        sidecars = {
          setup = { image = "public.ecr.aws/docker/library/busybox:stable", essential = false, vcpus = 0.25, memory_mib = 256 }
          proxy = { image = "444455556666.dkr.ecr.eu-west-1.amazonaws.com/tools/proxy@sha256:abc", ports = { "443" = {} }, health_check = { command = ["CMD", "check"] }, read_only = false }
        }
        volumes = {
          tmp   = {}
          files = { efs = { file_system_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0", access_point_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0" } }
          disk  = { ebs = { size_gib = 100, iops = 4000, throughput = 250, file_system = "ext4" } }
        }
      }
    }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].command) == jsonencode(["serve"]) && jsonencode(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].entryPoint) == jsonencode(["/bin/app"]) && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].workingDirectory == "/app" && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].user == "1000:1000" && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].stopTimeout == 60 && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].environment[0].name == "LEVEL" && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].environment[0].value == "info"
    error_message = "The fields of the main container arrive."
  }

  assert {
    condition     = toset([for port in jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].portMappings : "${port.containerPort}/${port.protocol}/${try(port.appProtocol, "-")}"]) == toset(["8080/tcp/-", "9090/tcp/grpc", "5353/udp/-"])
    error_message = "The ports arrive."
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].healthCheck.retries == 5 && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].healthCheck.interval == 30 && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].healthCheck.timeout == 5 && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].healthCheck.startPeriod == 30 && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].ulimits[0].softLimit == 1024 && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].ulimits[0].hardLimit == 4096 && toset([for other in jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].dependsOn : "${other.containerName} ${other.condition}"]) == toset(["setup SUCCESS", "proxy HEALTHY"])
    error_message = "Health check, limits and order arrive."
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].mountPoints[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].mountPoints[*].sourceVolume, "files")].readOnly && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].mountPoints[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].mountPoints[*].sourceVolume, "tmp")].containerPath == "/tmp"
    error_message = "The mounts arrive."
  }

  assert {
    condition     = aws_ecs_task_definition.this["web"].cpu == "1024" && aws_ecs_task_definition.this["web"].memory == "2048" && aws_ecs_task_definition.this["web"].ephemeral_storage[0].size_in_gib == 50 && length(aws_ecs_task_definition.this["web"].volume) == 3 && length([for volume in aws_ecs_task_definition.this["web"].volume : volume if volume.configure_at_launch]) == 1 && one(flatten([for volume in aws_ecs_task_definition.this["web"].volume : volume.efs_volume_configuration])).transit_encryption == "ENABLED" && one(flatten([for volume in aws_ecs_task_definition.this["web"].volume : volume.efs_volume_configuration])).file_system_id == "fs-0123456789abcdef0"
    error_message = "Size and volumes arrive, and EFS uses TLS."
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "setup")].cpu == 256 && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "setup")].memory == 256 && !jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "setup")].essential && !jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "proxy")].readonlyRootFilesystem
    error_message = "The sidecars arrive."
  }

  assert {
    condition     = jsonencode([for statement in local.execution_statements["web"] : statement.Sid]) == jsonencode(["WriteLogs", "SignInToImages", "PullImages", "ReadSecrets", "ReadParameters", "DecryptSecrets"]) && toset(local.execution_statements["web"][2].Resource) == toset(["arn:aws:ecr:us-east-1:111122223333:repository/shop/web", "arn:aws:ecr:eu-west-1:444455556666:repository/tools/proxy"]) && jsonencode(local.execution_statements["web"][3].Resource) == jsonencode(["arn:aws:secretsmanager:us-east-1:111122223333:secret:login-AbCdEf"]) && jsonencode(local.execution_statements["web"][4].Resource) == jsonencode(["arn:aws:ssm:us-east-1:111122223333:parameter/token"]) && length(local.execution_statements["web"][5].Resource) == 2
    error_message = "The role that starts containers reads only these images and secrets."
  }

  assert {
    condition     = jsonencode([for statement in local.task_statements["web"] : statement.Sid]) == jsonencode(["UseFilesFiles"]) && jsonencode(local.task_statements["web"][0].Action) == jsonencode(["elasticfilesystem:ClientMount"])
    error_message = "The app may only read the files."
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].volume_configuration[0].name == "disk" && aws_ecs_service.terraform["web"].volume_configuration[0].managed_ebs_volume[0].size_in_gb == 100 && aws_ecs_service.terraform["web"].volume_configuration[0].managed_ebs_volume[0].iops == 4000 && aws_ecs_service.terraform["web"].volume_configuration[0].managed_ebs_volume[0].throughput == 250 && aws_ecs_service.terraform["web"].volume_configuration[0].managed_ebs_volume[0].volume_type == "gp3" && aws_ecs_service.terraform["web"].volume_configuration[0].managed_ebs_volume[0].file_system_type == "ext4" && aws_ecs_service.terraform["web"].volume_configuration[0].managed_ebs_volume[0].encrypted && aws_ecs_service.terraform["web"].volume_configuration[0].managed_ebs_volume[0].kms_key_id == var.kms_key_arn
    error_message = "Every copy gets an encrypted volume."
  }

  assert {
    condition     = jsonencode([for statement in local.infrastructure_statements["web"] : statement.Sid]) == jsonencode(["FindKey", "EncryptVolumes", "LendKeyToVolumes"]) && jsonencode(keys(module.service_infrastructure_role)) == jsonencode(["web"]) && !contains(local.infrastructure_statements["web"][1].Action, "kms:ReEncryptTo") && output.release_role_arns["web"] == "arn:aws:iam::111122223333:role/mocked"
    error_message = "ECS may use the key only for volumes."
  }
}

run "container_fields_off" {
  command   = apply
  state_key = "fields"

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port  = 8080
      }
    }
  }

  assert {
    condition     = length(aws_ecs_service.terraform["web"].volume_configuration) + length(module.service_infrastructure_role) == 0 && aws_ecs_service.terraform["web"].arn == run.container_fields.service_arns["web"]
    error_message = "The extras go, the service stays."
  }
}

run "volume_from_snapshot" {
  command   = apply
  state_key = "volume_from_snapshot"

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { disk = { ebs = { snapshot_id = "snap-0123456789abcdef0", type = "io2", iops = 500 } } }
        mounts  = { disk = { path = "/data" } }
      }
    }
  }

  assert {
    condition     = contains(local.infrastructure_statements["web"][1].Action, "kms:ReEncryptTo")
    error_message = "A snapshot needs one right more."
  }
}

run "aws_key" {
  command   = apply
  state_key = "aws_key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { disk = { ebs = { size_gib = 1 } } }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].volume_configuration[0].managed_ebs_volume[0].kms_key_id == null && aws_ecs_service.terraform["web"].volume_configuration[0].managed_ebs_volume[0].encrypted && length(local.infrastructure_statements["web"]) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "The volumes use the key of AWS."
  }
}

run "efs_write" {
  command   = apply
  state_key = "efs_write"

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { files_two = { efs = { file_system_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0", access_point_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0" } } }
        mounts  = { files_two = { path = "/files" } }
      }
    }
  }

  assert {
    condition     = local.task_statements["web"][0].Sid == "UseFilesFilesTwo" && contains(local.task_statements["web"][0].Action, "elasticfilesystem:ClientWrite") && jsonencode(local.task_statements["web"][0].Condition.StringEquals["elasticfilesystem:AccessPointArn"]) == jsonencode(["arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0"])
    error_message = "A mount that can write needs the right for it, only through the access point."
  }
}

run "s3_files" {
  command   = apply
  state_key = "s3_files"

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { shared = { s3_files = { file_system_arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0", access_point_arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0" } } }
        mounts  = { shared = { path = "/files" } }
      }
      reader = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { shared = { s3_files = { file_system_arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0", access_point_arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0" } } }
        mounts  = { shared = { path = "/files", read_only = true } }
      }
    }
  }

  assert {
    condition     = one(one(aws_ecs_task_definition.this["web"].volume).s3files_volume_configuration).file_system_arn == "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0" && endswith(one(one(aws_ecs_task_definition.this["web"].volume).s3files_volume_configuration).access_point_arn, "/access-point/fsap-0123456789abcdef0") && length(one(aws_ecs_task_definition.this["web"].volume).efs_volume_configuration) == 0
    error_message = "The volume must name the file system and its access point."
  }

  assert {
    condition     = local.task_statements["web"][0].Action == ["s3files:ClientMount", "s3files:ClientWrite"] && local.task_statements["reader"][0].Action == ["s3files:ClientMount"] && jsonencode(local.task_statements["web"][0].Condition.StringEquals["s3files:AccessPointArn"]) == jsonencode(["arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0"])
    error_message = "Only a mount that can write gets the right for it, and only through the access point."
  }
}

run "bad_s3_files" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { a = { s3_files = { file_system_arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0", access_point_arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-1123456789abcdef0/access-point/fsap-0123456789abcdef0" } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "two_kinds_of_volume" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { a = { ebs = { size_gib = 10 }, s3_files = { file_system_arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0", access_point_arn = "arn:aws:s3files:us-east-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0" } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "zone_without_arm" {
  command   = plan
  state_key = "zone_without_arm"

  variables {
    services = {
      web = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0" }
    }
  }

  override_data {
    target = data.aws_subnet.service["/shared:1"]
    values = { availability_zone = "us-east-1c", availability_zone_id = "use1-az3" }
  }

  expect_failures = [aws_ecs_service.terraform["web"]]
}

run "zone_without_arm_for_x86" {
  command   = plan
  state_key = "zone_without_arm"

  variables {
    services = {
      web = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0", architecture = "x86_64" }
    }
  }

  override_data {
    target = data.aws_subnet.service["/shared:1"]
    values = { availability_zone = "us-east-1c", availability_zone_id = "use1-az3" }
  }

  assert {
    condition     = length(local.zones_without_arm["web"]) == 0
    error_message = "The zone is only a problem for ARM."
  }
}

run "spot" {
  command   = apply
  state_key = "spot"

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity = { fargate = { base = 1, weight = 0 }, fargate_spot = { weight = 1 } }
      }
    }
  }

  assert {
    condition     = toset([for share in aws_ecs_service.terraform["web"].capacity_provider_strategy : "${share.capacity_provider} ${share.weight} ${share.base}"]) == toset(["FARGATE 0 1", "FARGATE_SPOT 1 0"])
    error_message = "One copy is safe, the rest is on Spot."
  }
}

run "managed_servers" {
  command   = apply
  state_key = "managed_servers"

  variables {
    managed_servers = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    services = {
      web = {
        image      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity   = { main = {} }
        vcpus      = 1.5
        memory_mib = 3000
        gpus       = 1
      }
    }
  }

  assert {
    condition     = aws_ecs_task_definition.this["web"].requires_compatibilities == toset(["MANAGED_INSTANCES"]) && one(aws_ecs_service.terraform["web"].capacity_provider_strategy).capacity_provider == "shop-prod-main-main" && aws_ecs_task_definition.this["web"].cpu == "1536" && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].resourceRequirements[0].type == "GPU" && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].resourceRequirements[0].value == "1"
    error_message = "The service runs on servers of AWS, with any size."
  }
}

run "default_capacity" {
  command   = apply
  state_key = "default_capacity"

  variables {
    managed_servers = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    cluster         = { default_capacity = { main = {} } }
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"

      }
    }
  }

  assert {
    condition     = aws_ecs_task_definition.this["web"].requires_compatibilities == toset(["MANAGED_INSTANCES"]) && one(aws_ecs_service.terraform["web"].capacity_provider_strategy).capacity_provider == "shop-prod-main-main"
    error_message = "A service without capacity follows the cluster."
  }
}

run "every_server" {
  command   = apply
  state_key = "every_server"

  variables {
    own_servers = { mine = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-1111-4111-8111-111111111111:autoScalingGroupName/mine" } }
    services = {
      web = {
        image               = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        run_on_every_server = true
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].scheduling_strategy == "DAEMON" && aws_ecs_service.terraform["web"].launch_type == "EC2" && aws_ecs_service.terraform["web"].desired_count == null && length(aws_ecs_service.terraform["web"].capacity_provider_strategy) == 0 && aws_ecs_service.terraform["web"].deployment_minimum_healthy_percent == 50 && length(aws_appautoscaling_target.fixed_limits) == 0 && aws_ecs_task_definition.this["web"].requires_compatibilities == toset(["EC2"])
    error_message = "One copy on each server, without scaling."
  }
}

run "existing_cluster" {
  command   = apply
  state_key = "existing_cluster"

  variables {
    existing_cluster = { arn = "arn:aws:ecs:us-east-1:111122223333:cluster/other" }
    cluster_details  = { capacity_providers = { big = { name = "other-big", runs_on = "own_servers" } }, shell_logs = { log_group_arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/ecs/other/shell", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222" } }
    services = {
      web = {
        image        = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity     = { big = {} }
        shell_access = true
        read_only    = false
      }
    }
  }

  assert {
    condition     = length(aws_ecs_cluster.this) == 0 && aws_ecs_service.terraform["web"].cluster == "arn:aws:ecs:us-east-1:111122223333:cluster/other" && one(aws_ecs_service.terraform["web"].capacity_provider_strategy).capacity_provider == "other-big" && aws_ecs_task_definition.this["web"].requires_compatibilities == toset(["EC2"]) && aws_appautoscaling_target.fixed_limits["web"].resource_id == "service/other/shop-prod-main-web"
    error_message = "The service joins the cluster of another call."
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].enable_execute_command && jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].linuxParameters.initProcessEnabled && jsonencode([for statement in local.task_statements["web"] : statement.Sid]) == jsonencode(["OpenShell", "FindShellLogs", "WriteShellLogs", "DecryptShell"]) && jsonencode(local.task_statements["web"][2].Resource) == jsonencode(["arn:aws:logs:us-east-1:111122223333:log-group:/aws/ecs/other/shell:*"]) && jsonencode(local.task_statements["web"][3].Resource) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"])
    error_message = "The shell has only the rights it needs."
  }
}

run "network_of_the_service" {
  command   = apply
  state_key = "network_of_the_service"

  variables {
    network = null
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        network = { subnet_ids = ["subnet-0a1b2c3d4e5f60003"], security_group_ids = ["sg-0a1b2c3d4e5f60003"], one_zone = true, public_ip = true }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].network_configuration[0].assign_public_ip && aws_ecs_service.terraform["web"].network_configuration[0].subnets == toset(["subnet-0a1b2c3d4e5f60003"])
    error_message = "A service can have its own network and a public address."
  }
}

run "one_zone_refused" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        network = { subnet_ids = ["subnet-0a1b2c3d4e5f60003"] }
      }
    }
  }

  expect_failures = [aws_ecs_service.terraform["web"]]
}

run "load_balancer" {
  command   = apply
  state_key = "load_balancer"

  variables {
    services = {
      web = {
        image                      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port                       = 8080
        ports                      = { "9090" = {} }
        health_check_grace_seconds = 30
        load_balancers             = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef" }, admin = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/c/0123456789abcdef", port = 9090 } }
      }
    }
  }

  assert {
    condition     = toset([for balancer in aws_ecs_service.terraform["web"].load_balancer : "${balancer.container_name} ${balancer.container_port} ${length(balancer.advanced_configuration)}"]) == toset(["app 8080 0", "app 9090 0"]) && aws_ecs_service.terraform["web"].health_check_grace_period_seconds == 30 && length(module.service_infrastructure_role) == 0
    error_message = "Requests go to the port of the service or of the entry."
  }
}

run "blue_green" {
  command   = apply
  state_key = "release"

  variables {
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port           = 8080
        load_balancers = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef", release = { other_target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/b/0123456789abcdef", listener_rule_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/aaaaaaaaaaaaaaaa", test_listener_rule_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/bbbbbbbbbbbbbbbb" } } }
        release        = { type = "blue_green", keep_old_minutes = 0, alarm_names = ["errors"], hooks = { check = { stages = ["after_test_traffic", "before_start"], lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:check", details = { LEVEL = "full" } }, approve = { stages = ["before_traffic"], pause = { timeout_minutes = 60, on_timeout = "continue" } } } }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].deployment_configuration[0].strategy == "BLUE_GREEN" && aws_ecs_service.terraform["web"].deployment_configuration[0].bake_time_in_minutes == "0" && aws_ecs_service.terraform["web"].alarms[0].enable && aws_ecs_service.terraform["web"].alarms[0].rollback && aws_ecs_service.terraform["web"].alarms[0].alarm_names == toset(["errors"])
    error_message = "All users move at once, and an alarm goes back."
  }

  assert {
    condition     = one(aws_ecs_service.terraform["web"].load_balancer).advanced_configuration[0].alternate_target_group_arn == "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/b/0123456789abcdef" && one(aws_ecs_service.terraform["web"].load_balancer).advanced_configuration[0].production_listener_rule == "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/aaaaaaaaaaaaaaaa" && one(aws_ecs_service.terraform["web"].load_balancer).advanced_configuration[0].test_listener_rule == "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/bbbbbbbbbbbbbbbb"
    error_message = "Both target groups and rules arrive."
  }

  assert {
    condition     = one([for hook in aws_ecs_service.terraform["web"].deployment_configuration[0].lifecycle_hook : hook if hook.target_type == "AWS_LAMBDA"]).lifecycle_stages == tolist(["POST_TEST_TRAFFIC_SHIFT", "PRE_SCALE_UP"]) && jsondecode(one([for hook in aws_ecs_service.terraform["web"].deployment_configuration[0].lifecycle_hook : hook if hook.target_type == "AWS_LAMBDA"]).hook_details).LEVEL == "full" && one([for hook in aws_ecs_service.terraform["web"].deployment_configuration[0].lifecycle_hook : hook if hook.target_type == "PAUSE"]).timeout_configuration[0].action == "CONTINUE" && one([for hook in aws_ecs_service.terraform["web"].deployment_configuration[0].lifecycle_hook : hook if hook.target_type == "PAUSE"]).timeout_configuration[0].timeout_in_minutes == "60" && one([for hook in aws_ecs_service.terraform["web"].deployment_configuration[0].lifecycle_hook : hook if hook.target_type == "PAUSE"]).role_arn == null
    error_message = "Both hooks arrive."
  }

  assert {
    condition     = jsonencode([for statement in local.infrastructure_statements["web"] : statement.Sid]) == jsonencode(["ReadLoadBalancers", "MoveCopies", "MoveRequests", "CallHooks"]) && toset(local.infrastructure_statements["web"][1].Resource) == toset(["arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef", "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/b/0123456789abcdef"]) && toset(local.infrastructure_statements["web"][2].Resource) == toset(["arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/aaaaaaaaaaaaaaaa", "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/bbbbbbbbbbbbbbbb", "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/shop/0123456789abcdef/0123456789abcdef"]) && jsonencode(local.infrastructure_statements["web"][3].Resource) == jsonencode(["arn:aws:lambda:us-east-1:111122223333:function:check", "arn:aws:lambda:us-east-1:111122223333:function:check:*"])
    error_message = "ECS may change only these groups, rules and functions."
  }
}

run "canary" {
  command   = apply
  state_key = "release"

  variables {
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port           = 8080
        load_balancers = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef", release = { other_target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/b/0123456789abcdef", listener_rule_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/aaaaaaaaaaaaaaaa", test_listener_rule_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/bbbbbbbbbbbbbbbb" } } }
        release        = { type = "canary", canary_percent = 5, wait_minutes = 20 }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].deployment_configuration[0].strategy == "CANARY" && aws_ecs_service.terraform["web"].deployment_configuration[0].canary_configuration[0].canary_percent == 5 && aws_ecs_service.terraform["web"].deployment_configuration[0].canary_configuration[0].canary_bake_time_in_minutes == "20" && aws_ecs_service.terraform["web"].deployment_configuration[0].bake_time_in_minutes == "10" && length(aws_ecs_service.terraform["web"].deployment_configuration[0].lifecycle_hook) == 0 && aws_ecs_service.terraform["web"].arn == run.blue_green.service_arns["web"]
    error_message = "Five percent first, the rest after 20 minutes."
  }
}

run "linear_network_load_balancer" {
  command   = apply
  state_key = "linear_network_load_balancer"

  variables {
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port           = 8080
        load_balancers = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef", release = { other_target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/b/0123456789abcdef", listener_rule_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/net/shop/0123456789abcdef/aaaaaaaaaaaaaaaa" } } }
        release        = { type = "linear", step_percent = 25, wait_until_done = true, auto_rollback = false }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].deployment_configuration[0].strategy == "LINEAR" && aws_ecs_service.terraform["web"].deployment_configuration[0].linear_configuration[0].step_percent == 25 && aws_ecs_service.terraform["web"].deployment_configuration[0].linear_configuration[0].step_bake_time_in_minutes == "10" && aws_ecs_service.terraform["web"].wait_for_steady_state && aws_ecs_service.terraform["web"].deployment_circuit_breaker[0].enable && !aws_ecs_service.terraform["web"].deployment_circuit_breaker[0].rollback && aws_ecs_service.terraform["web"].timeouts.update == "160m"
    error_message = "A quarter more every ten minutes, and the apply waits long enough."
  }

  assert {
    condition     = jsonencode(local.infrastructure_statements["web"][2].Resource) == jsonencode(["arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/net/shop/0123456789abcdef/aaaaaaaaaaaaaaaa"])
    error_message = "ECS may change only this listener."
  }
}

run "canary_and_linear_defaults" {
  command   = apply
  state_key = "canary_and_linear_defaults"

  variables {
    cluster = { namespace = { arn = "arn:aws:servicediscovery:us-east-1:111122223333:namespace/ns-abc123" } }

    services = {
      one   = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0", port = 80, service_connect = { endpoints = { one = {} } }, release = { type = "canary" } }
      two   = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0", port = 80, service_connect = { endpoints = { two = {} } }, release = { type = "linear" } }
      three = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0", release = { type = "blue_green" } }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["one"].deployment_configuration[0].canary_configuration[0].canary_percent == 10 && aws_ecs_service.terraform["two"].deployment_configuration[0].linear_configuration[0].step_percent == 20 && aws_ecs_service.terraform["three"].deployment_configuration[0].strategy == "BLUE_GREEN"
    error_message = "The steps have defaults, and work without a load balancer."
  }
}

run "rolling_limits" {
  command   = apply
  state_key = "rolling_limits"

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { min = 2 }
        release = { min_healthy = 50, max_healthy = 100 }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].deployment_minimum_healthy_percent == 50 && aws_ecs_service.terraform["web"].deployment_maximum_percent == 100 && aws_ecs_service.terraform["web"].availability_zone_rebalancing == "DISABLED"
    error_message = "AWS refuses to balance zones without room for one copy more."
  }
}

run "rolling_with_two_target_groups" {
  command   = apply
  state_key = "rolling_with_two_target_groups"

  variables {
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port           = 8080
        load_balancers = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef", release = { other_target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/b/0123456789abcdef", listener_rule_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/aaaaaaaaaaaaaaaa", test_listener_rule_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/bbbbbbbbbbbbbbbb" } } }
        release        = { type = "rolling" }
      }
    }
  }

  assert {
    condition     = length(one(aws_ecs_service.terraform["web"].load_balancer).advanced_configuration) == 1 && aws_ecs_service.terraform["web"].deployment_configuration[0].strategy == "ROLLING"
    error_message = "The second target group can be there before the type changes."
  }
}

run "service_connect" {
  command   = apply
  state_key = "service_connect"

  variables {
    services = {
      web = {
        image           = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port            = 8080
        ports           = { "8080" = { app_protocol = "http" } }
        service_connect = { namespace_arn = "arn:aws:servicediscovery:us-east-1:111122223333:namespace/ns-abc123", access_logs = true, endpoints = { "orders.shop" = { listen_port = 80, request_timeout_seconds = 30, test_header = { name = "x-test", value = "yes" } } } }
        release         = { type = "blue_green" }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].service_connect_configuration[0].enabled && aws_ecs_service.terraform["web"].service_connect_configuration[0].namespace == "arn:aws:servicediscovery:us-east-1:111122223333:namespace/ns-abc123" && aws_ecs_service.terraform["web"].service_connect_configuration[0].service[0].port_name == "port-8080-tcp" && aws_ecs_service.terraform["web"].service_connect_configuration[0].service[0].discovery_name == "orders-shop" && aws_ecs_service.terraform["web"].service_connect_configuration[0].service[0].client_alias[0].dns_name == "orders.shop" && aws_ecs_service.terraform["web"].service_connect_configuration[0].service[0].client_alias[0].port == 80
    error_message = "Others call the app by its name."
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].service_connect_configuration[0].service[0].timeout[0].per_request_timeout_seconds == 30 && aws_ecs_service.terraform["web"].service_connect_configuration[0].service[0].timeout[0].idle_timeout_seconds == 300 && aws_ecs_service.terraform["web"].service_connect_configuration[0].service[0].client_alias[0].test_traffic_rules[0].header[0].name == "x-test" && aws_ecs_service.terraform["web"].service_connect_configuration[0].service[0].client_alias[0].test_traffic_rules[0].header[0].value[0].exact == "yes"
    error_message = "One time limit does not switch off the other."
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].service_connect_configuration[0].access_log_configuration[0].format == "JSON" && aws_ecs_service.terraform["web"].service_connect_configuration[0].access_log_configuration[0].include_query_parameters == "DISABLED" && aws_ecs_service.terraform["web"].service_connect_configuration[0].log_configuration[0].options["awslogs-group"] == "/aws/ecs/shop-prod-main/web"
    error_message = "Requests are in the log group."
  }
}

run "service_connect_client" {
  command   = apply
  state_key = "service_connect_client"

  variables {
    cluster = { namespace = { arn = "arn:aws:servicediscovery:us-east-1:111122223333:namespace/ns-abc123" } }

    services = {
      web = {
        image           = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        service_connect = {}
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].service_connect_configuration[0].enabled && length(aws_ecs_service.terraform["web"].service_connect_configuration[0].service) == 0 && length(aws_ecs_service.terraform["web"].service_connect_configuration[0].log_configuration) == 0
    error_message = "The app only calls others."
  }
}

run "vpc_lattice" {
  command   = apply
  state_key = "vpc_lattice"

  variables {
    services = {
      web = {
        image       = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port        = 8080
        vpc_lattice = { main = { target_group_arn = "arn:aws:vpc-lattice:us-east-1:111122223333:targetgroup/tg-0123456789abcdef0" } }
      }
    }
  }

  assert {
    condition     = one(aws_ecs_service.terraform["web"].vpc_lattice_configurations).port_name == "port-8080-tcp" && aws_ecs_service.terraform["web"].health_check_grace_period_seconds == 60 && jsonencode([for statement in local.infrastructure_statements["web"] : statement.Sid]) == jsonencode(["UseLattice", "ReadNetwork"])
    error_message = "VPC Lattice gets the copies."
  }
}

run "cloud_map" {
  command   = apply
  state_key = "cloud_map"

  variables {
    services = {
      web = {
        image     = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port      = 8080
        cloud_map = { registry_arn = "arn:aws:servicediscovery:us-east-1:111122223333:service/srv-abc123", port = 8080 }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].service_registries[0].registry_arn == "arn:aws:servicediscovery:us-east-1:111122223333:service/srv-abc123" && aws_ecs_service.terraform["web"].service_registries[0].container_name == "app" && aws_ecs_service.terraform["web"].service_registries[0].container_port == 8080
    error_message = "The copies are in DNS."
  }
}

run "scaling_by_load" {
  command   = apply
  state_key = "scaling"

  variables {
    cluster = { container_insights = "basic" }
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port           = 8080
        copies         = { min = 2, max = 10 }
        load_balancers = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef" } }
        scaling        = { cpu = 50, memory = 70, requests = { per_copy = 500, load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop/0123456789abcdef" }, queue = { name = "orders", messages_per_copy = 20 }, forecast = "on", forecast_lead_seconds = 600, only_add = true, wait_after_adding_seconds = 60 }
      }
    }
  }

  assert {
    condition     = aws_appautoscaling_target.fixed_limits["web"].min_capacity == 2 && aws_appautoscaling_target.fixed_limits["web"].max_capacity == 10
    error_message = "The limits arrive."
  }

  assert {
    condition     = aws_appautoscaling_policy.cpu["web"].target_tracking_scaling_policy_configuration[0].target_value == 50 && aws_appautoscaling_policy.cpu["web"].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type == "ECSServiceAverageCPUUtilization" && aws_appautoscaling_policy.cpu["web"].target_tracking_scaling_policy_configuration[0].scale_out_cooldown == 60 && aws_appautoscaling_policy.cpu["web"].target_tracking_scaling_policy_configuration[0].scale_in_cooldown == 300 && aws_appautoscaling_policy.memory["web"].target_tracking_scaling_policy_configuration[0].target_value == 70 && aws_appautoscaling_policy.memory["web"].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type == "ECSServiceAverageMemoryUtilization"
    error_message = "CPU and memory are held."
  }

  assert {
    condition     = aws_appautoscaling_policy.requests["web"].target_tracking_scaling_policy_configuration[0].target_value == 500 && aws_appautoscaling_policy.requests["web"].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].resource_label == "app/shop/0123456789abcdef/targetgroup/a/0123456789abcdef"
    error_message = "Requests of this target group are held."
  }

  assert {
    condition     = aws_appautoscaling_policy.queue["web"].target_tracking_scaling_policy_configuration[0].target_value == 20 && one([for metric in aws_appautoscaling_policy.queue["web"].target_tracking_scaling_policy_configuration[0].customized_metric_specification[0].metrics : metric.expression if metric.return_data]) == "messages / copies"
    error_message = "Messages for each copy are held."
  }

  assert {
    condition     = aws_appautoscaling_policy.forecast["web"].predictive_scaling_policy_configuration[0].mode == "ForecastAndScale" && aws_appautoscaling_policy.forecast["web"].predictive_scaling_policy_configuration[0].max_capacity_breach_behavior == "HonorMaxCapacity" && aws_appautoscaling_policy.forecast["web"].predictive_scaling_policy_configuration[0].metric_specification[0].target_value == "50" && aws_appautoscaling_policy.forecast["web"].predictive_scaling_policy_configuration[0].metric_specification[0].predefined_metric_pair_specification[0].predefined_metric_type == "ECSServiceCPUUtilization"
    error_message = "The forecast adds copies before the rush."
  }

  assert {
    condition     = aws_appautoscaling_policy.forecast["web"].predictive_scaling_policy_configuration[0].scheduling_buffer_time == 600 && alltrue([for policy in [aws_appautoscaling_policy.cpu["web"], aws_appautoscaling_policy.memory["web"], aws_appautoscaling_policy.requests["web"], aws_appautoscaling_policy.queue["web"]] : policy.target_tracking_scaling_policy_configuration[0].disable_scale_in])
    error_message = "Copies start 10 minutes early, and none of the rules may remove one."
  }

  assert {
    condition     = !aws_appautoscaling_target.fixed_limits["web"].suspended_state[0].dynamic_scaling_in_suspended && !aws_appautoscaling_target.fixed_limits["web"].suspended_state[0].dynamic_scaling_out_suspended && !aws_appautoscaling_target.fixed_limits["web"].suspended_state[0].scheduled_scaling_suspended
    error_message = "Scaling must not be paused by default."
  }
}

run "scaling_off" {
  command   = apply
  state_key = "scaling"

  variables {
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port           = 8080
        copies         = { min = 3 }
        load_balancers = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef" } }
      }
    }
  }

  assert {
    condition     = length(aws_appautoscaling_policy.cpu) + length(aws_appautoscaling_policy.memory) + length(aws_appautoscaling_policy.requests) + length(aws_appautoscaling_policy.queue) + length(aws_appautoscaling_policy.forecast) == 0 && aws_appautoscaling_target.fixed_limits["web"].min_capacity == 3 && aws_appautoscaling_target.fixed_limits["web"].max_capacity == 3
    error_message = "A fixed number again."
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].desired_count == 2 && aws_ecs_service.terraform["web"].arn == run.scaling_by_load.service_arns["web"]
    error_message = "The service stays, and Terraform does not set the number itself."
  }
}

run "scaling_by_schedule" {
  command   = apply
  state_key = "scaling"

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { min = 2, max = 10 }
        scaling = { schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 4, max = 20 }, night = { expression = "cron(0 20 * * ? *)", start_time = "2027-01-01T00:00:00Z", end_time = "2027-02-01T00:00:00Z", min = 0, max = 2 } } }
      }
    }
  }

  assert {
    condition     = length(aws_appautoscaling_target.fixed_limits) == 0 && aws_appautoscaling_target.scheduled["web"].min_capacity == 2 && aws_appautoscaling_target.scheduled["web"].max_capacity == 10
    error_message = "The other target takes over."
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.this["web/day"].schedule == "cron(0 7 ? * MON-FRI *)" && aws_appautoscaling_scheduled_action.this["web/day"].timezone == "Europe/Berlin" && aws_appautoscaling_scheduled_action.this["web/day"].scalable_target_action[0].min_capacity == "4" && aws_appautoscaling_scheduled_action.this["web/day"].scalable_target_action[0].max_capacity == "20" && aws_appautoscaling_scheduled_action.this["web/night"].timezone == "UTC" && aws_appautoscaling_scheduled_action.this["web/night"].scalable_target_action[0].min_capacity == "0"
    error_message = "Day and night have their limits."
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.this["web/night"].start_time == "2027-01-01T00:00:00Z" && aws_appautoscaling_scheduled_action.this["web/night"].end_time == "2027-02-01T00:00:00Z" && aws_appautoscaling_scheduled_action.this["web/day"].start_time == null && aws_appautoscaling_scheduled_action.this["web/day"].end_time == null
    error_message = "A schedule must count only between its two times."
  }

  assert {
    condition     = aws_appautoscaling_policy.cpu["web"].target_tracking_scaling_policy_configuration[0].target_value == 60
    error_message = "CPU is held in between."
  }
}

run "scaling_schedule_new_limits" {
  command   = apply
  state_key = "scaling"

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { min = 3, max = 12 }
        scaling = { schedules = { day = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 4, max = 20 }, night = { expression = "cron(0 20 * * ? *)", min = 0, max = 2 } } }
      }
    }
  }

  assert {
    condition     = aws_appautoscaling_target.scheduled["web"].min_capacity == 3 && aws_appautoscaling_target.scheduled["web"].max_capacity == 12 && terraform_data.scaling["web"].triggers_replace.limits == "3 to 12"
    error_message = "New limits make a new target, because AWS changes the old one itself."
  }
}

run "scale_from_zero" {
  command   = apply
  state_key = "scale_from_zero"

  variables {
    cluster = { container_insights = "basic" }
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { min = 0, max = 5 }
        scaling = { queue = { name = "orders.fifo", messages_per_copy = 20 } }
      }
    }
  }

  assert {
    condition     = one([for metric in aws_appautoscaling_policy.queue["web"].target_tracking_scaling_policy_configuration[0].customized_metric_specification[0].metrics : metric.expression if metric.return_data]) == "IF(copies + 0 * messages > 0, messages / (copies + 0 * messages), messages)" && aws_ecs_service.terraform["web"].desired_count == 0 && length(aws_appautoscaling_policy.cpu) == 0
    error_message = "A queue starts the first copy."
  }
}

run "stopped" {
  command   = apply
  state_key = "stopped"

  variables {
    services = {
      web = {
        image  = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies = { min = 0 }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].desired_count == 0 && aws_appautoscaling_target.fixed_limits["web"].max_capacity == 0
    error_message = "The app is stopped."
  }
}

run "forecast_watch" {
  command   = apply
  state_key = "forecast_watch"

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { min = 2, max = 4 }
        scaling = { forecast = "watch" }
      }
    }
  }

  assert {
    condition     = aws_appautoscaling_policy.forecast["web"].predictive_scaling_policy_configuration[0].mode == "ForecastOnly" && aws_appautoscaling_policy.forecast["web"].predictive_scaling_policy_configuration[0].scheduling_buffer_time == 300 && !aws_appautoscaling_policy.cpu["web"].target_tracking_scaling_policy_configuration[0].disable_scale_in
    error_message = "The forecast only shows."
  }
}

run "pipeline" {
  command   = apply
  state_key = "pipeline"

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release  = { managed_by = "pipeline" }
        deployer = { principal_arns = { github = "arn:aws:iam::111122223333:role/github" }, repository_arns = { web = "arn:aws:ecr:us-east-1:111122223333:repository/shop/web" } }
      }
    }
  }

  assert {
    condition     = length(aws_ecs_service.terraform) == 0 && aws_ecs_service.pipeline["web"].name == "shop-prod-main-web" && aws_ecs_service.pipeline["web"].desired_count == 1 && aws_ecs_service.pipeline["web"].task_definition == "arn:aws:ecs:us-east-1:111122223333:task-definition/mocked:1"
    error_message = "The service of the pipeline has the same settings."
  }

  assert {
    condition     = jsonencode([for statement in local.deployer_statements["web"] : statement.Sid]) == jsonencode(["ReadVersions", "MakeVersions", "Release", "WatchReleases", "UseRoles", "LogInToEcr", "PushImages"]) && jsonencode(local.deployer_statements["web"][1].Resource) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:task-definition/shop-prod-main-web:*"]) && jsonencode(local.deployer_statements["web"][2].Resource) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:service/shop-prod-main/shop-prod-main-web"]) && local.deployer_statements["web"][3].Resource[1] == "arn:aws:ecs:us-east-1:111122223333:service-deployment/shop-prod-main/shop-prod-main-web/*" && local.deployer_statements["web"][4].Condition.StringEquals["iam:PassedToService"] == "ecs-tasks.amazonaws.com" && jsonencode(local.deployer_statements["web"][6].Resource) == jsonencode(["arn:aws:ecr:us-east-1:111122223333:repository/shop/web"])
    error_message = "The pipeline may only release this service."
  }

  assert {
    condition     = output.deployer_role_arns["web"] == "arn:aws:iam::111122223333:role/mocked" && module.deployer_role["web"].name == "shop-prod-main-web-ecs-deployer-us-east-1"
    error_message = "The role is an output."
  }
}

run "pipeline_ignores_versions" {
  command   = apply
  state_key = "pipeline"

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        command  = ["new"]
        release  = { managed_by = "pipeline" }
        deployer = { principal_arns = { github = "arn:aws:iam::111122223333:role/github" }, repository_arns = { web = "arn:aws:ecr:us-east-1:111122223333:repository/shop/web" } }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.pipeline["web"].arn == run.pipeline.service_arns["web"] && aws_ecs_service.pipeline["web"].task_definition == "arn:aws:ecs:us-east-1:111122223333:task-definition/mocked:1"
    error_message = "A new version of the settings waits for the pipeline."
  }
}

run "own_roles" {
  command   = apply
  state_key = "own_roles"

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    services = {
      web = {
        image               = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes             = { disk = { ebs = { size_gib = 1 } } }
        role                = { arn = "arn:aws:iam::111122223333:role/app" }
        execution_role      = { arn = "arn:aws:iam::111122223333:role/start" }
        infrastructure_role = { arn = "arn:aws:iam::111122223333:role/infra" }
      }
    }
  }

  assert {
    condition     = length(module.role) + length(module.execution_role) + length(module.service_infrastructure_role) == 0 && aws_ecs_task_definition.this["web"].task_role_arn == "arn:aws:iam::111122223333:role/app" && aws_ecs_task_definition.this["web"].execution_role_arn == "arn:aws:iam::111122223333:role/start" && aws_ecs_service.terraform["web"].volume_configuration[0].managed_ebs_volume[0].role_arn == "arn:aws:iam::111122223333:role/infra"
    error_message = "Own roles are used, and none is made."
  }
}

run "more_policies" {
  command   = apply
  state_key = "more_policies"

  variables {
    services = {
      web = {
        image                      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        managed_policy_arns        = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
        inline_policies            = { read = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Action = ["s3:GetObject"], Resource = ["arn:aws:s3:::shop/*"] }] }) }
        execution_policy_arns      = ["arn:aws:iam::111122223333:policy/start"]
        volumes                    = { disk = { ebs = { size_gib = 1 } } }
        infrastructure_policy_arns = ["arn:aws:iam::111122223333:policy/infra"]
      }
    }
  }

  assert {
    condition     = jsonencode(keys(module.role)) == jsonencode(["web"]) && jsonencode(keys(module.execution_role)) == jsonencode(["web"]) && jsonencode(keys(module.service_infrastructure_role)) == jsonencode(["web"])
    error_message = "Every role takes more policies."
  }
}

run "no_logs" {
  command   = apply
  state_key = "no_logs"

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        logs  = { create = false }
      }
    }
  }

  assert {
    condition     = length(module.log_group) + length(output.log_group_names) == 0 && !can(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[index(jsondecode(aws_ecs_task_definition.this["web"].container_definitions)[*].name, "app")].logConfiguration) && jsonencode([for statement in local.execution_statements["web"] : statement.Sid]) == jsonencode(["SignInToImages", "PullImages"])
    error_message = "No log group and no right to write."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    cluster = { container_insights = "basic" }
    alarms  = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", disabled = ["web_memory"], thresholds = { web_cpu = 70, web_running_copies = 2 } }
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { disk = { ebs = { size_gib = 1 } } }
      }
    }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["web_cpu", "web_running_copies", "web_volume_space"]) && local.alarms["web_cpu"].threshold == 70 && local.alarms["web_cpu"].dimensions.ClusterName == "shop-prod-main" && local.alarms["web_cpu"].dimensions.ServiceName == "shop-prod-main-web" && local.alarms["web_cpu"].comparison_operator == "GreaterThanThreshold" && local.alarms["web_volume_space"].metric_name == "EBSFilesystemUtilization"
    error_message = "Alarms have the name of the service, and single ones can be off."
  }

  assert {
    condition     = local.alarms["web_running_copies"].threshold == 2 && local.alarms["web_running_copies"].comparison_operator == "LessThanThreshold" && local.alarms["web_running_copies"].treat_missing_data == "breaching" && local.alarms["web_running_copies"].namespace == "ECS/ContainerInsights"
    error_message = "No running copy sends no number, and that is an alarm."
  }

  assert {
    condition     = output.alarm_arns["web_cpu"] == "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked"
    error_message = "The ARNs are an output."
  }
}

run "alarms_default_keys" {
  command   = apply
  state_key = "alarms_default_keys"

  variables {
    alarms = { create = true }
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"

      }
    }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["web_cpu", "web_memory"])
    error_message = "Alarms without a good default need a threshold."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"

      }
    }
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "All alarms are gone."
  }
}

run "alerts" {
  command   = apply
  state_key = "alerts"

  variables {
    alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }, web = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", services = ["web"], events = ["release_waiting", "copy_crashed", "spot_stopped", "release_done", "release_started", "hook_failed"], enabled = false } }
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern).source) == jsonencode(["aws.ecs"]) && length(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern)["$or"]) == 2 && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern)["$or"][0].detail.eventName) == jsonencode(["SERVICE_DEPLOYMENT_FAILED"]) && jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern)["$or"][0].resources[0].prefix == "arn:aws:ecs:us-east-1:111122223333:service/shop-prod-main/shop-prod-main-" && contains(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern)["$or"][1].detail.eventName, "SERVICE_TASK_PLACEMENT_FAILURE")
    error_message = "Failed releases and starts of all services."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["web"].event_pattern)["$or"][0].detail.group) == jsonencode(["service:shop-prod-main-web"]) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["web"].event_pattern)["$or"][0].detail.stopCode) == jsonencode(["EssentialContainerExited", "TaskFailedToStart"]) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["web"].event_pattern)["$or"][0].detail.lastStatus) == jsonencode(["STOPPED"]) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["web"].event_pattern)["$or"][1].detail.serviceArn) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:service/shop-prod-main/shop-prod-main-web"]) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["web"].event_pattern)["$or"][4].detail.eventName) == jsonencode(["HOOK_AWAITING_ACTION"])
    error_message = "Only events of this service."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["ops"].name == "shop-prod-main-ecs-ops" && aws_cloudwatch_event_rule.alert["ops"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["web"].state == "DISABLED" && aws_cloudwatch_event_target.alert["ops"].arn == "arn:aws:sns:us-east-1:111122223333:alerts"
    error_message = "The rules have their names and the topic."
  }
}

run "alert_with_one_event" {
  command   = apply
  state_key = "alert_with_one_event"

  variables {
    alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["release_failed"] } }
  }

  assert {
    condition     = !can(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern)["$or"]) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern).detail.eventName) == jsonencode(["SERVICE_DEPLOYMENT_FAILED"]) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern).source) == jsonencode(["aws.ecs"])
    error_message = "EventBridge ignores $or with one entry, so one event stands alone."
  }
}

run "deployer_repository_can_be_pulled" {
  command   = apply
  state_key = "deployer_repository_can_be_pulled"

  variables {
    services = {
      web = {
        image    = "public.ecr.aws/nginx/nginx:1"
        release  = { managed_by = "pipeline" }
        deployer = { principal_arns = { ci = "arn:aws:iam::111122223333:role/ci" }, repository_arns = { web = "arn:aws:ecr:us-east-1:111122223333:repository/shop/web" } }
      }
      fips = { image = "111122223333.dkr.ecr-fips.us-east-1.amazonaws.com/shop/fips:1" }
    }
  }

  assert {
    condition     = jsonencode(one([for statement in local.execution_statements["web"] : statement if statement.Sid == "PullImages"]).Resource) == jsonencode(["arn:aws:ecr:us-east-1:111122223333:repository/shop/web"]) && jsonencode(one([for statement in local.execution_statements["fips"] : statement if statement.Sid == "PullImages"]).Resource) == jsonencode(["arn:aws:ecr:us-east-1:111122223333:repository/shop/fips"])
    error_message = "A service must be able to pull what its pipeline pushes, also from a FIPS address."
  }
}

run "refuses_every_server_with_ebs" {
  command = plan

  variables {
    own_servers = { box = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-1111-4111-8111-111111111111:autoScalingGroupName/box" } }
    services    = { agent = { image = "public.ecr.aws/x/agent:1", run_on_every_server = true, volumes = { data = { ebs = { size_gib = 10 } } }, mounts = { data = { path = "/data" } } } }
  }

  expect_failures = [var.services]
}

run "refuses_running_copies_without_insights" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { web_running_copies = 2 } }
  }

  expect_failures = [var.alarms]
}

run "alerts_off" {
  command   = apply
  state_key = "alerts"

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "The alerts are gone."
  }
}

run "alerts_with_servers" {
  command   = apply
  state_key = "alerts_with_servers"

  variables {
    managed_servers = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    alerts          = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  assert {
    condition     = length(jsondecode(aws_cloudwatch_event_rule.alert["ops"].event_pattern)["$or"]) == 3
    error_message = "Events of servers come too."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  providers = { aws = aws.china }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    services    = { web = { image = "111122223333.dkr.ecr.cn-north-1.amazonaws.com.cn/shop/web:1.0", secrets = { A = "arn:aws-cn:secretsmanager:cn-north-1:111122223333:secret:a-AbCdEf" }, volumes = { disk = { ebs = { size_gib = 1 } } } } }
  }

  assert {
    condition     = jsonencode(local.execution_statements["web"][2].Resource) == jsonencode(["arn:aws-cn:ecr:cn-north-1:111122223333:repository/shop/web"]) && local.execution_statements["web"][4].Condition.StringLike["kms:ViaService"][0] == "secretsmanager.*.amazonaws.com.cn" && local.infrastructure_statements["web"][1].Condition.StringEquals["kms:ViaService"] == "ec2.cn-north-1.amazonaws.com.cn" && local.service["web"].arn == "arn:aws-cn:ecs:cn-north-1:111122223333:service/shop-prod-main/shop-prod-main-web"
    error_message = "ARNs have the partition of China."
  }
}

run "bad_application" {
  command = plan

  variables {
    application = "-x"
  }

  expect_failures = [var.application]
}

run "bad_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "bad_name" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "bad_name_length" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "bad_tags_count" {
  command = plan

  variables {
    tags = { for number in range(47) : "t${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "bad_tags_aws" {
  command = plan

  variables {
    tags = { "aws:x" = "y" }
  }

  expect_failures = [var.tags]
}

run "bad_subnet_id" {
  command = plan

  variables {
    network = { subnet_ids = ["vpc-1"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  expect_failures = [var.network]
}

run "bad_group_id" {
  command = plan

  variables {
    network = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = [] }
  }

  expect_failures = [var.network]
}

run "bad_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "bad_key" {
  command = plan

  variables {
    kms_key_arn = "alias/main"
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_multi_region_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-11111111111141118111111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "bad_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "bad_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["web_x"] }
  }

  expect_failures = [var.alarms]
}

run "bad_alarm_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { web_cpu = 0 } }
  }

  expect_failures = [var.alarms]
}

run "bad_alert_label" {
  command = plan

  variables {
    alerts = { Ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_topic" {
  command = plan

  variables {
    alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_service" {
  command = plan

  variables {
    alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", services = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_event" {
  command = plan

  variables {
    alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["server_unhealthy"] } }
  }

  expect_failures = [var.alerts]
}

run "bad_alert_too_long" {
  command = plan

  variables {
    alerts   = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", services = [for number in range(20) : "service-${number}"] } }
    services = { for number in range(20) : "service-${number}" => { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0" } }
  }

  expect_failures = [aws_cloudwatch_event_rule.alert]
}

run "bad_label" {
  command = plan

  variables {
    services = {
      Web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"

      }
    }
  }

  expect_failures = [var.services]
}

run "bad_label_shell" {
  command = plan

  variables {
    services = {
      shell = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"

      }
    }
  }

  expect_failures = [var.services]
}

run "bad_label_cluster" {
  command = plan

  variables {
    services = {
      cluster = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"

      }
    }
  }

  expect_failures = [var.services]
}

run "bad_label_of_servers" {
  command = plan

  variables {
    managed_servers = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    services = {
      main = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"

      }
    }
  }

  expect_failures = [var.services]
}

run "bad_image" {
  command = plan

  variables {
    services = { web = { image = "a b" } }
  }

  expect_failures = [var.services]
}

run "bad_sidecar" {
  command = plan

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        sidecars = { app = { image = "x" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_variable" {
  command = plan

  variables {
    services = {
      web = {
        image                 = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        environment_variables = { "A B" = "x" }
      }
    }
  }

  expect_failures = [var.services]
}

run "variable_with_dots" {
  command   = apply
  state_key = "variable_with_dots"

  variables {
    services = {
      web = {
        image                 = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        environment_variables = { "discovery.type" = "single-node" }
      }
    }
  }

  assert {
    condition     = strcontains(aws_ecs_task_definition.this["web"].container_definitions, "discovery.type")
    error_message = "Some images want names with dots."
  }
}

run "service_connect_without_namespace" {
  command = plan

  variables {
    cluster = {}

    services = {
      web = {
        image           = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        service_connect = {}
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_variable_twice" {
  command = plan

  variables {
    services = {
      web = {
        image                 = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        environment_variables = { A = "x" }
        secrets               = { A = "arn:aws:ssm:us-east-1:111122223333:parameter/a" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_secret" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        secrets = { A = "password" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_secret_key" {
  command = plan

  variables {
    services = {
      web = {
        image                = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        secrets_kms_key_arns = ["x"]
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_fargate_vcpus" {
  command = plan

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        vcpus = 3
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_fargate_memory" {
  command = plan

  variables {
    services = {
      web = {
        image      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        memory_mib = 4096
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_server_vcpus" {
  command = plan

  variables {
    managed_servers = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity = { main = {} }
        vcpus    = 200
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_sidecar_size" {
  command = plan

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        sidecars = { a = { image = "x", memory_mib = 512 } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_architecture" {
  command = plan

  variables {
    services = {
      web = {
        image        = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        architecture = "arm"
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_storage" {
  command = plan

  variables {
    services = {
      web = {
        image                 = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        ephemeral_storage_gib = 20
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_storage_on_servers" {
  command = plan

  variables {
    managed_servers = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    services = {
      web = {
        image                 = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity              = { main = {} }
        ephemeral_storage_gib = 30
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_gpus" {
  command = plan

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        gpus  = 1
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_stop_timeout" {
  command = plan

  variables {
    services = {
      web = {
        image                = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        stop_timeout_seconds = 121
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_port" {
  command = plan

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port  = 70000
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_port_name" {
  command = plan

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        ports = { web = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_port_protocol" {
  command = plan

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        ports = { "53" = { protocol = "udp", app_protocol = "http" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_port_twice" {
  command = plan

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port     = 80
        sidecars = { a = { image = "x", ports = { "80" = {} } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_health_check" {
  command = plan

  variables {
    services = {
      web = {
        image        = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        health_check = { command = ["curl"], retries = 0 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_depends_on" {
  command = plan

  variables {
    services = {
      web = {
        image      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        depends_on = { a = "healthy" }
        sidecars   = { a = { image = "x" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_depends_on_end" {
  command = plan

  variables {
    services = {
      web = {
        image      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        depends_on = { a = "completed" }
        sidecars   = { a = { image = "x" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_mount" {
  command = plan

  variables {
    services = {
      web = {
        image  = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        mounts = { x = { path = "/x" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_limit" {
  command = plan

  variables {
    services = {
      web = {
        image  = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        limits = { nofile = { soft = 2, hard = 1 } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_two_ebs" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { a = { ebs = { size_gib = 1 } }, b = { ebs = { size_gib = 1 } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_efs" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { a = { efs = { file_system_arn = "x", access_point_arn = "y" } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_ebs_size" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { a = { ebs = {} } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_ebs_iops" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        volumes = { a = { ebs = { size_gib = 4, type = "io2" } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_capacity" {
  command = plan

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity = { x = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_capacity_mixed" {
  command = plan

  variables {
    managed_servers = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity = { main = {}, fargate = {} }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_capacity_weight" {
  command = plan

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity = { fargate = { weight = 0 } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_capacity_base" {
  command = plan

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity = { fargate = { base = 1 }, fargate_spot = { base = 1 } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_capacity_none" {
  command = plan

  variables {
    cluster = { default_capacity = {} }
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"

      }
    }
  }

  expect_failures = [var.services]
}

run "bad_every_server" {
  command = plan

  variables {
    services = {
      web = {
        image               = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        run_on_every_server = true
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_every_server_copies" {
  command = plan

  variables {
    own_servers = { mine = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-1111-4111-8111-111111111111:autoScalingGroupName/mine" } }
    services = {
      web = {
        image               = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        run_on_every_server = true
        copies              = { min = 2 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_every_server_healthy" {
  command = plan

  variables {
    own_servers = { mine = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-1111-4111-8111-111111111111:autoScalingGroupName/mine" } }
    services = {
      web = {
        image               = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        run_on_every_server = true
        release             = { min_healthy = 100 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_no_subnets" {
  command = plan

  variables {
    network = null
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"

      }
    }
  }

  expect_failures = [var.services]
}

run "bad_groups" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        network = { security_group_ids = ["x"] }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_public_ip" {
  command = plan

  variables {
    managed_servers = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity = { main = {} }
        network  = { public_ip = true }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_target_group" {
  command = plan

  variables {
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port           = 80
        load_balancers = { main = { target_group_arn = "x" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_target_port" {
  command = plan

  variables {
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        load_balancers = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_rule_of_a_listener" {
  command = plan

  variables {
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port           = 80
        load_balancers = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef", release = { other_target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/b/0123456789abcdef", listener_rule_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener/app/shop/0123456789abcdef/0123456789abcdef" } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_one_target_group" {
  command = plan

  variables {
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port           = 80
        release        = { type = "canary" }
        load_balancers = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_connect_port" {
  command = plan

  variables {
    services = {
      web = {
        image           = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        service_connect = { endpoints = { a = {} } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_connect_timeout" {
  command = plan

  variables {
    services = {
      web = {
        image           = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port            = 80
        service_connect = { endpoints = { a = { idle_timeout_seconds = 5 } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_test_header" {
  command = plan

  variables {
    services = {
      web = {
        image           = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port            = 80
        service_connect = { endpoints = { a = { test_header = { name = "a", value = "b" } } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_lattice" {
  command = plan

  variables {
    services = {
      web = {
        image       = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port        = 80
        vpc_lattice = { a = { target_group_arn = "x" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_lattice_release" {
  command = plan

  variables {
    services = {
      web = {
        image       = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        port        = 80
        release     = { type = "blue_green" }
        vpc_lattice = { a = { target_group_arn = "arn:aws:vpc-lattice:us-east-1:111122223333:targetgroup/tg-0123456789abcdef0" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_cloud_map" {
  command = plan

  variables {
    services = {
      web = {
        image     = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        cloud_map = { registry_arn = "x" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_grace" {
  command = plan

  variables {
    services = {
      web = {
        image                      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        health_check_grace_seconds = -1
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_managed_by" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { managed_by = "me" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_release_type" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { type = "x" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_canary_without_traffic" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { type = "canary" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_canary_percent" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { canary_percent = 10 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_keep_old" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { keep_old_minutes = 5 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_healthy" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { max_healthy = 100 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_healthy_blue_green" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { type = "blue_green", min_healthy = 50 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_release_alarm" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { alarm_names = ["arn:aws:x"] }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_hook_rolling" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { hooks = { a = { stages = ["before_start"], lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:check" } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_hook_stage" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { type = "blue_green", hooks = { a = { stages = ["x"], lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:check" } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_hook_pause_stage" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { type = "blue_green", hooks = { a = { stages = ["during_traffic"], pause = {} } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_hook_target" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { type = "blue_green", hooks = { a = { stages = ["before_start"] } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_copies" {
  command = plan

  variables {
    services = {
      web = {
        image  = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies = { min = 3, max = 2 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_copies_zero" {
  command = plan

  variables {
    services = {
      web = {
        image  = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies = { min = 0, max = 2 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_scaling_fixed" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        scaling = { memory = 60 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_scaling_nothing" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { max = 4 }
        scaling = { cpu = 0 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_scaling_percent" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { max = 4 }
        scaling = { cpu = 101 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_forecast" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { max = 4 }
        scaling = { memory = 60, forecast = "on" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_requests" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { max = 4 }
        scaling = { requests = { per_copy = 1, load_balancer_arn = "x" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_requests_release" {
  command = plan

  variables {
    services = {
      web = {
        image          = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies         = { max = 4 }
        scaling        = { requests = { per_copy = 1, load_balancer_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop/0123456789abcdef" } }
        port           = 8080
        load_balancers = { main = { target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/a/0123456789abcdef", release = { other_target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/b/0123456789abcdef", listener_rule_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/aaaaaaaaaaaaaaaa", test_listener_rule_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:listener-rule/app/shop/0123456789abcdef/0123456789abcdef/bbbbbbbbbbbbbbbb" } } }
        release        = { type = "canary" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_queue_without_insights" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { max = 4 }
        scaling = { queue = { name = "a", messages_per_copy = 1 } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_queue" {
  command = plan

  variables {
    cluster = { container_insights = "basic" }
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { max = 4 }
        scaling = { queue = { name = "https://a", messages_per_copy = 1 } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_schedule" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        scaling = { schedules = { a = { expression = "0 7 * * *", min = 1, max = 2 } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_schedule_limits" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        scaling = { schedules = { a = { expression = "rate(1 day)", min = 3, max = 2 } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_scaling_wait" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { max = 4 }
        scaling = { wait_after_adding_seconds = -1 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_role" {
  command = plan

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        role  = { arn = "x" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_role_policies" {
  command = plan

  variables {
    services = {
      web = {
        image               = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        role                = { arn = "arn:aws:iam::111122223333:role/a" }
        managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_infrastructure_policies" {
  command = plan

  variables {
    services = {
      web = {
        image                      = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        infrastructure_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_policy" {
  command = plan

  variables {
    services = {
      web = {
        image               = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        managed_policy_arns = ["x"]
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_policy_name" {
  command = plan

  variables {
    services = {
      web = {
        image           = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        inline_policies = { module = "{}" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_deployer" {
  command = plan

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        deployer = { principal_arns = { a = "arn:aws:iam::111122223333:role/a" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_deployer_principal" {
  command = plan

  variables {
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release  = { managed_by = "pipeline" }
        deployer = { principal_arns = { a = "*" } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_shell" {
  command = plan

  variables {
    services = {
      web = {
        image        = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        shell_access = true
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_log_days" {
  command = plan

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        logs  = { retention_in_days = 4 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_service_tags" {
  command = plan

  variables {
    services = {
      web = {
        image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        tags  = { "aws:x" = "y" }
      }
    }
  }

  expect_failures = [var.services]
}

run "placement" {
  command   = apply
  state_key = "placement"

  variables {
    own_servers = { mine = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-1111-4111-8111-111111111111:autoScalingGroupName/mine" } }
    services = {
      web = {
        image     = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity  = { mine = {} }
        placement = { pack_by = "memory", only_on = ["attribute:ecs.instance-type =~ m7g.*"] }
      }
      jobs = {
        image     = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity  = { mine = {} }
        release   = { managed_by = "pipeline" }
        placement = { pack_by = "cpu" }
      }
      agent = {
        image               = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        run_on_every_server = true
        placement           = { only_on = ["attribute:ecs.os-type == linux"] }
      }
    }
  }

  assert {
    condition     = jsonencode([for rule in aws_ecs_service.terraform["web"].ordered_placement_strategy : [rule.type, rule.field]]) == jsonencode([["spread", "attribute:ecs.availability-zone"], ["binpack", "memory"]]) && one(aws_ecs_service.terraform["web"].placement_constraints).type == "memberOf" && one(aws_ecs_service.terraform["web"].placement_constraints).expression == "attribute:ecs.instance-type =~ m7g.*" && aws_ecs_service.terraform["web"].availability_zone_rebalancing == "ENABLED"
    error_message = "Zones come first, then few servers, and only the servers of the rule."
  }

  assert {
    condition     = aws_ecs_service.pipeline["jobs"].ordered_placement_strategy[1].field == "cpu" && length(aws_ecs_service.pipeline["jobs"].placement_constraints) == 0 && length(aws_ecs_service.terraform["agent"].ordered_placement_strategy) == 0 && one(aws_ecs_service.terraform["agent"].placement_constraints).expression == "attribute:ecs.os-type == linux"
    error_message = "Placement must work with a pipeline and on every server too."
  }
}

run "placement_off" {
  command   = apply
  state_key = "placement"

  variables {
    own_servers = { mine = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-1111-4111-8111-111111111111:autoScalingGroupName/mine" } }
    services = {
      web = {
        image    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity = { mine = {} }
      }
    }
  }

  assert {
    condition     = length(aws_ecs_service.terraform["web"].ordered_placement_strategy) == 0 && length(aws_ecs_service.terraform["web"].placement_constraints) == 0
    error_message = "Without placement AWS decides."
  }
}

run "scaling_paused" {
  command   = apply
  state_key = "scaling_paused"

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { min = 2, max = 4 }
        scaling = { paused = true }
      }
      night = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        scaling = { paused = true, schedules = { off = { expression = "cron(0 20 * * ? *)", min = 0, max = 0 } } }
      }
    }
  }

  assert {
    condition     = alltrue([for target in [aws_appautoscaling_target.fixed_limits["web"], aws_appautoscaling_target.scheduled["night"]] : target.suspended_state[0].dynamic_scaling_in_suspended && target.suspended_state[0].dynamic_scaling_out_suspended && target.suspended_state[0].scheduled_scaling_suspended])
    error_message = "A pause must stop the rules and the schedules."
  }
}

run "bad_placement_on_fargate" {
  command = plan

  variables {
    services = {
      web = {
        image     = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        placement = { pack_by = "memory" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_placement_field" {
  command = plan

  variables {
    own_servers = { mine = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-1111-4111-8111-111111111111:autoScalingGroupName/mine" } }
    services = {
      web = {
        image     = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity  = { mine = {} }
        placement = { pack_by = "disk" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_placement_every_server" {
  command = plan

  variables {
    own_servers = { mine = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-1111-4111-8111-111111111111:autoScalingGroupName/mine" } }
    services = {
      web = {
        image               = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        run_on_every_server = true
        placement           = { pack_by = "cpu" }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_placement_rule" {
  command = plan

  variables {
    own_servers = { mine = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-1111-4111-8111-111111111111:autoScalingGroupName/mine" } }
    services = {
      web = {
        image     = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        capacity  = { mine = {} }
        placement = { only_on = [" "] }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_forecast_lead" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies  = { max = 4 }
        scaling = { forecast_lead_seconds = 600 }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_only_add" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        scaling = { only_add = true }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_paused_every_server" {
  command = plan

  variables {
    own_servers = { mine = { auto_scaling_group_arn = "arn:aws:autoscaling:us-east-1:111122223333:autoScalingGroup:11111111-1111-4111-8111-111111111111:autoScalingGroupName/mine" } }
    services = {
      web = {
        image               = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        run_on_every_server = true
        scaling             = { paused = true }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_schedule_time" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        scaling = { schedules = { a = { expression = "rate(1 day)", min = 1, max = 2, start_time = "tomorrow" } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "bad_schedule_order" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        scaling = { schedules = { a = { expression = "rate(1 day)", min = 1, max = 2, start_time = "2027-02-01T00:00:00Z", end_time = "2027-01-01T00:00:00Z" } } }
      }
    }
  }

  expect_failures = [var.services]
}

run "more_copies" {
  command   = apply
  state_key = "more_copies"

  variables {
    services = {
      web = {
        image  = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        copies = { min = 2 }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].desired_count == 2 && aws_appautoscaling_target.fixed_limits["web"].min_capacity == 2 && aws_appautoscaling_target.fixed_limits["web"].max_capacity == 2
    error_message = "Two copies when asked for."
  }
}

run "one_copy_stops_first" {
  command   = apply
  state_key = "one_copy_stops_first"

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { min_healthy = 0, max_healthy = 100 }
      }
    }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].desired_count == 1 && aws_ecs_service.terraform["web"].deployment_minimum_healthy_percent == 0
    error_message = "One copy may stop before the new one starts."
  }
}

run "bad_healthy_one_copy" {
  command = plan

  variables {
    services = {
      web = {
        image   = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/web:1.0"
        release = { min_healthy = 50, max_healthy = 150 }
      }
    }
  }

  expect_failures = [var.services]
}
