variables {
  application = "shop"
  environment = "prod"
  name        = "reports"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  compute_environments = {
    main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }
  }

  job_queues      = { main = { compute_environments = ["main"] } }
  job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1" } }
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
    defaults = { map_public_ip_on_launch = false }
  }

  mock_data "aws_eks_cluster" {
    defaults = { version = "1.35", access_config = [{ authentication_mode = "API", bootstrap_cluster_creator_admin_permissions = false }] }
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

  mock_resource "aws_batch_compute_environment" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:compute-environment/mocked" }
  }

  mock_resource "aws_batch_job_queue" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/mocked" }
  }

  mock_resource "aws_batch_job_definition" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked:3", arn_prefix = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked" }
  }

  mock_resource "aws_batch_scheduling_policy" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:scheduling-policy/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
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
    defaults = { map_public_ip_on_launch = false }
  }

  mock_data "aws_eks_cluster" {
    defaults = { version = "1.35", access_config = [{ authentication_mode = "API", bootstrap_cluster_creator_admin_permissions = false }] }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_instance_profile" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:instance-profile/mocked" }
  }

  mock_resource "aws_launch_template" {
    defaults = { id = "lt-0123456789abcdef0", latest_version = 7 }
  }

  mock_resource "aws_batch_compute_environment" {
    defaults = { arn = "arn:aws-cn:batch:cn-north-1:111122223333:compute-environment/mocked" }
  }

  mock_resource "aws_batch_job_queue" {
    defaults = { arn = "arn:aws-cn:batch:cn-north-1:111122223333:job-queue/mocked" }
  }

  mock_resource "aws_batch_job_definition" {
    defaults = { arn = "arn:aws-cn:batch:cn-north-1:111122223333:job-definition/mocked:3", arn_prefix = "arn:aws-cn:batch:cn-north-1:111122223333:job-definition/mocked" }
  }

  mock_resource "aws_batch_scheduling_policy" {
    defaults = { arn = "arn:aws-cn:batch:cn-north-1:111122223333:scheduling-policy/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-cn:cloudwatch:cn-north-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:log-group:mocked" }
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

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Disabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_subnet" {
    defaults = { map_public_ip_on_launch = false }
  }

  mock_data "aws_eks_cluster" {
    defaults = { version = "1.35", access_config = [{ authentication_mode = "API", bootstrap_cluster_creator_admin_permissions = false }] }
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

  mock_resource "aws_batch_compute_environment" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:compute-environment/mocked" }
  }

  mock_resource "aws_batch_job_queue" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/mocked" }
  }

  mock_resource "aws_batch_job_definition" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked:3", arn_prefix = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked" }
  }

  mock_resource "aws_batch_scheduling_policy" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:scheduling-policy/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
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

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_subnet" {
    defaults = { map_public_ip_on_launch = false }
  }

  mock_data "aws_eks_cluster" {
    defaults = { version = "1.35", access_config = [{ authentication_mode = "API", bootstrap_cluster_creator_admin_permissions = false }] }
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

  mock_resource "aws_batch_compute_environment" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:compute-environment/mocked" }
  }

  mock_resource "aws_batch_job_queue" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/mocked" }
  }

  mock_resource "aws_batch_job_definition" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked:3", arn_prefix = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked" }
  }

  mock_resource "aws_batch_scheduling_policy" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:scheduling-policy/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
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

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_state = "Enabled", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_data "aws_subnet" {
    defaults = { map_public_ip_on_launch = false }
  }

  mock_data "aws_eks_cluster" {
    defaults = { version = "1.35", access_config = [{ authentication_mode = "API", bootstrap_cluster_creator_admin_permissions = false }] }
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

  mock_resource "aws_batch_compute_environment" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:compute-environment/mocked" }
  }

  mock_resource "aws_batch_job_queue" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/mocked" }
  }

  mock_resource "aws_batch_job_definition" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked:3", arn_prefix = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked" }
  }

  mock_resource "aws_batch_scheduling_policy" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:scheduling-policy/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }
}

mock_provider "aws" {
  alias = "public_subnets"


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
    defaults = { availability_zone = "us-east-1a", map_public_ip_on_launch = true }
  }

  mock_data "aws_eks_cluster" {
    defaults = { version = "1.35", access_config = [{ authentication_mode = "API", bootstrap_cluster_creator_admin_permissions = false }] }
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

  mock_resource "aws_batch_compute_environment" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:compute-environment/mocked" }
  }

  mock_resource "aws_batch_job_queue" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/mocked" }
  }

  mock_resource "aws_batch_job_definition" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked:3", arn_prefix = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked" }
  }

  mock_resource "aws_batch_scheduling_policy" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:scheduling-policy/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }
}

mock_provider "aws" {
  alias = "old_eks"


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
    defaults = { map_public_ip_on_launch = false }
  }

  mock_data "aws_eks_cluster" {
    defaults = { version = "1.35", access_config = [{ authentication_mode = "CONFIG_MAP", bootstrap_cluster_creator_admin_permissions = false }] }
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

  mock_resource "aws_batch_compute_environment" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:compute-environment/mocked" }
  }

  mock_resource "aws_batch_job_queue" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-queue/mocked" }
  }

  mock_resource "aws_batch_job_definition" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked:3", arn_prefix = "arn:aws:batch:us-east-1:111122223333:job-definition/mocked" }
  }

  mock_resource "aws_batch_scheduling_policy" {
    defaults = { arn = "arn:aws:batch:us-east-1:111122223333:scheduling-policy/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }
}

run "defaults" {
  state_key = "main"
  command   = apply

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  assert {
    condition     = aws_batch_compute_environment.this["main"].compute_resources[0].type == "FARGATE" && aws_batch_compute_environment.this["main"].compute_resources[0].max_vcpus == 16 && aws_batch_compute_environment.this["main"].state == "ENABLED" && aws_batch_compute_environment.this["main"].type == "MANAGED"
    error_message = "Fargate with 16 vCPUs is the default."
  }

  assert {
    condition     = aws_batch_compute_environment.this["main"].compute_resources[0].allocation_strategy == null && length(aws_batch_compute_environment.this["main"].compute_resources[0].launch_template) == 0 && aws_batch_compute_environment.this["main"].name_prefix == "shop-prod-reports-main-"
    error_message = "Fargate has no server settings, and the name can be replaced without an outage."
  }

  assert {
    condition     = aws_batch_compute_environment.this["main"].tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-reports-main", ManagedBy = "Terraform" })
    error_message = "Governance tags must be there."
  }

  assert {
    condition     = aws_batch_job_queue.this["main"].name == "shop-prod-reports-main" && aws_batch_job_queue.this["main"].priority == 1 && aws_batch_job_queue.this["main"].scheduling_policy_arn == null && length(aws_batch_job_queue.this["main"].job_state_time_limit_action) == 0
    error_message = "The queue has its name and no extras."
  }

  assert {
    condition     = aws_batch_job_definition.this["daily"].type == "container" && aws_batch_job_definition.this["daily"].platform_capabilities == toset(["FARGATE"]) && aws_batch_job_definition.this["daily"].timeout[0].attempt_duration_seconds == 3600 && aws_batch_job_definition.this["daily"].retry_strategy[0].attempts == 1 && aws_batch_job_definition.this["daily"].propagate_tags && aws_batch_job_definition.this["daily"].deregister_on_new_revision
    error_message = "The job runs on Fargate, once and for an hour at most."
  }

  assert {
    condition     = jsondecode(aws_batch_job_definition.this["daily"].container_properties).readonlyRootFilesystem && jsondecode(aws_batch_job_definition.this["daily"].container_properties).networkConfiguration.assignPublicIp == "DISABLED" && jsondecode(aws_batch_job_definition.this["daily"].container_properties).runtimePlatform.cpuArchitecture == "ARM64" && jsonencode(jsondecode(aws_batch_job_definition.this["daily"].container_properties).resourceRequirements) == jsonencode([{ type = "VCPU", value = "0.25" }, { type = "MEMORY", value = "512" }])
    error_message = "The container is read-only, private, on ARM and of the smallest size."
  }

  assert {
    condition     = jsondecode(aws_batch_job_definition.this["daily"].container_properties).logConfiguration.options["awslogs-group"] == "/aws/batch/shop-prod-reports/jobs" && jsondecode(aws_batch_job_definition.this["daily"].container_properties).logConfiguration.options["awslogs-stream-prefix"] == "daily" && !contains(keys(jsondecode(aws_batch_job_definition.this["daily"].container_properties)), "command") && !contains(keys(jsondecode(aws_batch_job_definition.this["daily"].container_properties)), "enableExecuteCommand") && !contains(keys(jsondecode(aws_batch_job_definition.this["daily"].container_properties)), "ephemeralStorage")
    error_message = "Logs go to the group of the module, and unset fields are left out."
  }

  assert {
    condition     = length(module.log_group) == 1 && length(local.server_environments) == 0 && length(module.server_role) == 0 && length(module.start_role) == 0 && length(aws_iam_instance_profile.this) == 0 && length(aws_launch_template.this) == 0
    error_message = "Nothing for servers or starts exists."
  }

  assert {
    condition     = length(aws_scheduler_schedule.this) == 0 && length(aws_scheduler_schedule_group.this) == 0 && length(aws_cloudwatch_event_rule.start) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(local.alarms) == 0 && length(aws_eks_access_policy_association.this) == 0 && length(aws_batch_scheduling_policy.this) == 0
    error_message = "All options are off."
  }

  assert {
    condition     = jsonencode([for statement in local.execution_statements : statement.Sid]) == jsonencode(["WriteLogs", "SignInToImages", "PullImages"]) && jsonencode(local.execution_statements[2].Resource) == jsonencode(["arn:aws:ecr:us-east-1:111122223333:repository/shop/reports"]) && jsonencode(local.execution_statements[0].Resource) == jsonencode(["arn:aws:logs:us-east-1:111122223333:log-group:/aws/batch/shop-prod-reports/jobs:*"])
    error_message = "The role that starts containers reaches only this image and these logs."
  }

  assert {
    condition     = jsonencode(local.task_trust) == jsonencode({ "ecs-tasks.amazonaws.com" = { source_accounts = ["111122223333"] } })
    error_message = "Only ECS in this account may use the roles of the jobs."
  }

  assert {
    condition     = length(local.job_statements["daily"]) == 0
    error_message = "The code has no rights by default."
  }

  assert {
    condition     = output.job_queue_arns["main"] == "arn:aws:batch:us-east-1:111122223333:job-queue/mocked" && output.job_definition_arns["daily"] == "arn:aws:batch:us-east-1:111122223333:job-definition/mocked" && output.job_role_arns["daily"] == "arn:aws:iam::111122223333:role/mocked" && output.execution_role_arn == "arn:aws:iam::111122223333:role/mocked" && length(output.alarm_arns) == 0
    error_message = "Outputs must be filled."
  }

  assert {
    condition     = jsonencode(jsondecode(output.submit_policy_json).Statement[0].Resource) == jsonencode(["arn:aws:batch:us-east-1:111122223333:job-queue/mocked", "arn:aws:batch:us-east-1:111122223333:job-definition/mocked", "arn:aws:batch:us-east-1:111122223333:job-definition/mocked:*"])
    error_message = "The policy to start jobs names only the queue and the job."
  }
}

run "servers" {
  state_key = "servers"
  command   = apply

  override_data {
    target = data.aws_subnet.this["servers:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["servers:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { servers = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", max_vcpus = 64, min_vcpus = 2, instance_types = ["m7i", "c7i.large"], user_data = "Content-Type: multipart/mixed; boundary=x", placement_group = "near", root_disk = { size = 100, iops = 4000, throughput = 250 }, update = { stop_jobs = true, wait_minutes = 60 } } }
    job_queues           = { main = { compute_environments = ["servers"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", vcpus = 2, memory_mib = 1000, user = "app" } }
  }

  assert {
    condition     = aws_batch_compute_environment.this["servers"].compute_resources[0].type == "EC2" && aws_batch_compute_environment.this["servers"].compute_resources[0].allocation_strategy == "BEST_FIT_PROGRESSIVE" && aws_batch_compute_environment.this["servers"].compute_resources[0].min_vcpus == 2 && aws_batch_compute_environment.this["servers"].compute_resources[0].instance_type == toset(["m7i", "c7i.large"]) && aws_batch_compute_environment.this["servers"].compute_resources[0].placement_group == "near" && aws_batch_compute_environment.this["servers"].compute_resources[0].ec2_configuration[0].image_type == "ECS_AL2023" && aws_batch_compute_environment.this["servers"].compute_resources[0].launch_template[0].version == "7" && aws_batch_compute_environment.this["servers"].compute_resources[0].instance_role == "arn:aws:iam::111122223333:instance-profile/mocked"
    error_message = "The servers use Amazon Linux 2023 and the template."
  }

  assert {
    condition     = aws_batch_compute_environment.this["servers"].compute_resources[0].spot_iam_fleet_role == null && aws_batch_compute_environment.this["servers"].compute_resources[0].ec2_key_pair == null && aws_batch_compute_environment.this["servers"].compute_resources[0].bid_percentage == null
    error_message = "No Spot Fleet role and no SSH key."
  }

  assert {
    condition     = aws_batch_compute_environment.this["servers"].update_policy[0].terminate_jobs_on_update && aws_batch_compute_environment.this["servers"].update_policy[0].job_execution_timeout_minutes == 60
    error_message = "The update policy must reach AWS."
  }

  assert {
    condition     = aws_launch_template.this["servers"].metadata_options[0].http_tokens == "required" && aws_launch_template.this["servers"].metadata_options[0].http_put_response_hop_limit == 1 && aws_launch_template.this["servers"].key_name == null && length(aws_launch_template.this["servers"].monitoring) == 0
    error_message = "Only IMDSv2, no SSH key, and no paid monitoring."
  }

  assert {
    condition     = aws_launch_template.this["servers"].block_device_mappings[0].ebs[0].encrypted == "true" && aws_launch_template.this["servers"].block_device_mappings[0].ebs[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_launch_template.this["servers"].block_device_mappings[0].ebs[0].volume_type == "gp3" && aws_launch_template.this["servers"].block_device_mappings[0].ebs[0].volume_size == 100 && aws_launch_template.this["servers"].block_device_mappings[0].ebs[0].iops == 4000 && aws_launch_template.this["servers"].block_device_mappings[0].ebs[0].throughput == 250
    error_message = "The disk is encrypted with the key."
  }

  assert {
    condition     = base64decode(aws_launch_template.this["servers"].user_data) == "Content-Type: multipart/mixed; boundary=x"
    error_message = "The script must reach the template."
  }

  assert {
    condition     = jsonencode(local.server_policy_arns) == jsonencode(["arn:aws:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"]) && length(module.server_role) == 1
    error_message = "The servers get only the policy for ECS."
  }

  assert {
    condition     = aws_batch_job_definition.this["daily"].platform_capabilities == toset(["EC2"]) && jsondecode(aws_batch_job_definition.this["daily"].container_properties).user == "app" && !contains(keys(jsondecode(aws_batch_job_definition.this["daily"].container_properties)), "networkConfiguration") && !contains(keys(jsondecode(aws_batch_job_definition.this["daily"].container_properties)), "runtimePlatform")
    error_message = "Fields of Fargate are left out on servers."
  }
}

run "spot_and_gpu" {
  state_key = "spot_and_gpu"
  command   = apply

  override_data {
    target = data.aws_subnet.this["cheap:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["cheap:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["servers:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["servers:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { cheap = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], spot = true, enabled = false }, servers = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", spot = true, gpu = true, max_price_percent = 60, instance_types = ["g6"], image_id = "ami-0123456789abcdef0" } }
    job_queues           = {}
    job_definitions      = {}
    session_manager      = true
  }

  assert {
    condition     = aws_batch_compute_environment.this["cheap"].compute_resources[0].type == "FARGATE_SPOT" && aws_batch_compute_environment.this["cheap"].state == "DISABLED"
    error_message = "Fargate Spot must be used."
  }

  assert {
    condition     = aws_batch_compute_environment.this["servers"].compute_resources[0].type == "SPOT" && aws_batch_compute_environment.this["servers"].compute_resources[0].allocation_strategy == "SPOT_PRICE_CAPACITY_OPTIMIZED" && aws_batch_compute_environment.this["servers"].compute_resources[0].bid_percentage == 60 && aws_batch_compute_environment.this["servers"].compute_resources[0].ec2_configuration[0].image_type == "ECS_AL2023_NVIDIA" && aws_batch_compute_environment.this["servers"].compute_resources[0].ec2_configuration[0].image_id_override == "ami-0123456789abcdef0" && aws_batch_compute_environment.this["servers"].compute_resources[0].spot_iam_fleet_role == null
    error_message = "Spot uses the recommended strategy."
  }

  assert {
    condition     = contains(local.server_policy_arns, "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore")
    error_message = "Session Manager must be allowed."
  }

  assert {
    condition     = length(module.log_group) == 0 && length(module.execution_role) == 0 && output.execution_role_arn == null && output.submit_policy_json == null
    error_message = "Without jobs there is no log group and no role."
  }
}

run "kubernetes" {
  state_key = "kubernetes"
  command   = apply

  override_data {
    target = data.aws_subnet.this["cluster:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["cluster:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { cluster = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "eks" } }
    eks_cluster          = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", namespace = "batch-jobs", node_role_arn = "arn:aws:iam::111122223333:role/nodes" }
    job_queues           = { main = { compute_environments = ["cluster"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "eks", service_account = "reports", user = "1000", gpus = 1, vcpus = 0.5, command = ["run"], environment = { A = "1" }, volumes = { scratch = { path = "/tmp", size_gib = 5 } } } }
  }

  assert {
    condition     = aws_batch_compute_environment.this["cluster"].eks_configuration[0].eks_cluster_arn == "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main" && aws_batch_compute_environment.this["cluster"].eks_configuration[0].kubernetes_namespace == "batch-jobs" && aws_batch_compute_environment.this["cluster"].compute_resources[0].ec2_configuration[0].image_type == "EKS_AL2023" && aws_batch_compute_environment.this["cluster"].compute_resources[0].ec2_configuration[0].image_kubernetes_version == "1.35"
    error_message = "The environment uses the cluster and its version."
  }

  assert {
    condition     = aws_eks_access_policy_association.this[0].cluster_name == "shop-prod-main" && aws_eks_access_policy_association.this[0].policy_arn == "arn:aws:eks::aws:cluster-access-policy/AWSBatchNamespacePolicy" && aws_eks_access_policy_association.this[0].access_scope[0].type == "namespace" && aws_eks_access_policy_association.this[0].access_scope[0].namespaces == toset(["batch-jobs"]) && aws_eks_access_policy_association.this[0].principal_arn == "arn:aws:iam::111122223333:role/aws-service-role/batch.amazonaws.com/AWSServiceRoleForBatch"
    error_message = "Batch gets rights only in the namespace."
  }

  assert {
    condition     = aws_iam_instance_profile.this["eks"].role == "nodes" && length(module.server_role) == 0
    error_message = "The servers use the role of the nodes."
  }

  assert {
    condition     = aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].host_network == false && aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].service_account_name == "reports" && aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].containers[0].security_context[0].run_as_user == 1000 && aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].containers[0].security_context[0].read_only_root_file_system && !aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].containers[0].security_context[0].allow_privilege_escalation && !aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].containers[0].security_context[0].privileged
    error_message = "The pod is locked down."
  }

  assert {
    condition     = aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].containers[0].resources[0].limits == tomap({ cpu = "0.5", memory = "512Mi", "nvidia.com/gpu" = "1" }) && aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].containers[0].args == tolist(["run"]) && aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].volumes[0].empty_dir[0].size_limit == "5Gi" && aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].containers[0].volume_mounts[0].mount_path == "/tmp" && one(aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].containers[0].env).value == "1"
    error_message = "The container gets its settings."
  }

  assert {
    condition     = aws_batch_job_definition.this["daily"].container_properties == null && aws_batch_job_definition.this["daily"].platform_capabilities == null && length(module.log_group) == 0 && length(module.job_role) == 0
    error_message = "No ECS settings on EKS."
  }
}

run "kubernetes_access_by_others" {
  state_key = "kubernetes_access_by_others"
  command   = apply

  override_data {
    target = data.aws_subnet.this["cluster:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["cluster:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { cluster = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "eks" } }
    eks_cluster          = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", namespace = "batch-jobs", node_role_arn = "arn:aws:iam::111122223333:role/nodes", manage_access = false }
    job_queues           = { main = { compute_environments = ["cluster"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "eks" } }
  }

  assert {
    condition     = length(aws_eks_access_policy_association.this) == 0
    error_message = "No access policy."
  }

  assert {
    condition     = aws_batch_compute_environment.this["cluster"].compute_resources[0].instance_type == toset(["default_arm64"]) && aws_launch_template.this["cluster"].block_device_mappings[0].ebs[0].volume_size == 20
    error_message = "Servers for EKS are ARM by default, with a disk of the size of the image."
  }

  assert {
    condition     = aws_batch_job_definition.this["daily"].eks_properties[0].pod_properties[0].containers[0].resources[0].limits == tomap({ cpu = "0.25", memory = "512Mi" })
    error_message = "A job on EKS has the smallest size by default."
  }
}

run "job_with_everything" {
  state_key = "job_with_everything"
  command   = apply

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions           = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", vcpus = 2, memory_mib = 4096, architecture = "x86_64", command = ["go", "Ref::day"], parameters = { day = "today" }, environment = { B = "2" }, secrets = { TOKEN = "arn:aws:secretsmanager:us-east-1:111122223333:secret:token-AbCdEf:key::", OTHER = "arn:aws:ssm:us-east-1:111122223333:parameter/other" }, volumes = { scratch = { path = "/tmp" }, my-files = { path = "/files", efs = { file_system_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef0", access_point_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0" } }, see = { path = "/see", read_only = true, efs = { file_system_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:file-system/fs-0123456789abcdef1", access_point_arn = "arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef1" } } }, ephemeral_storage_gib = 50, public_ip = true, execute_command = true, readonly_root_filesystem = false, timeout_seconds = 0, attempts = 3, retry_rules = [{ action = "retry", status_reason = "Host EC2*" }, { action = "exit", exit_code = "1", reason = "x*" }], scheduling_priority = 5, keep_old_revisions = true, managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"], inline_policies = { own = "{}" } } }
    secrets_kms_key_arns      = ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]
    execution_policy_arns     = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    execution_inline_policies = { own = "{}" }
    permissions_boundary_arn  = "arn:aws:iam::111122223333:policy/limit"
    logs                      = { retention_in_days = 30 }
  }

  assert {
    condition     = jsondecode(aws_batch_job_definition.this["daily"].container_properties).ephemeralStorage.sizeInGiB == 50 && jsondecode(aws_batch_job_definition.this["daily"].container_properties).networkConfiguration.assignPublicIp == "ENABLED" && jsondecode(aws_batch_job_definition.this["daily"].container_properties).runtimePlatform.cpuArchitecture == "X86_64" && jsondecode(aws_batch_job_definition.this["daily"].container_properties).enableExecuteCommand && !jsondecode(aws_batch_job_definition.this["daily"].container_properties).readonlyRootFilesystem && jsonencode(jsondecode(aws_batch_job_definition.this["daily"].container_properties).command) == jsonencode(["go", "Ref::day"])
    error_message = "Each field must reach the container."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_batch_job_definition.this["daily"].container_properties).environment) == jsonencode([{ name = "B", value = "2" }]) && [for secret in jsondecode(aws_batch_job_definition.this["daily"].container_properties).secrets : secret.valueFrom if secret.name == "TOKEN"][0] == "arn:aws:secretsmanager:us-east-1:111122223333:secret:token-AbCdEf:key::"
    error_message = "Variables and secrets must be there."
  }

  assert {
    condition     = [for volume in jsondecode(aws_batch_job_definition.this["daily"].container_properties).volumes : volume if volume.name == "my-files"][0].efsVolumeConfiguration.transitEncryption == "ENABLED" && [for volume in jsondecode(aws_batch_job_definition.this["daily"].container_properties).volumes : volume if volume.name == "my-files"][0].efsVolumeConfiguration.authorizationConfig.accessPointId == "fsap-0123456789abcdef0" && [for volume in jsondecode(aws_batch_job_definition.this["daily"].container_properties).volumes : volume if volume.name == "my-files"][0].efsVolumeConfiguration.authorizationConfig.iam == "ENABLED" && length(jsondecode(aws_batch_job_definition.this["daily"].container_properties).mountPoints) == 3
    error_message = "Files are mounted with TLS and IAM."
  }

  assert {
    condition     = length(aws_batch_job_definition.this["daily"].timeout) == 0 && aws_batch_job_definition.this["daily"].retry_strategy[0].attempts == 3 && aws_batch_job_definition.this["daily"].retry_strategy[0].evaluate_on_exit[0].action == "RETRY" && aws_batch_job_definition.this["daily"].retry_strategy[0].evaluate_on_exit[0].on_status_reason == "Host EC2*" && aws_batch_job_definition.this["daily"].retry_strategy[0].evaluate_on_exit[1].on_exit_code == "1" && aws_batch_job_definition.this["daily"].retry_strategy[0].evaluate_on_exit[1].on_reason == "x*" && aws_batch_job_definition.this["daily"].scheduling_priority == 5 && !aws_batch_job_definition.this["daily"].deregister_on_new_revision && aws_batch_job_definition.this["daily"].parameters == tomap({ day = "today" })
    error_message = "Retry, limit and priority must be there."
  }

  assert {
    condition     = jsonencode([for statement in local.execution_statements : statement.Sid]) == jsonencode(["WriteLogs", "SignInToImages", "PullImages", "ReadSecrets", "ReadParameters", "DecryptSecrets"]) && jsonencode(local.execution_statements[3].Resource) == jsonencode(["arn:aws:secretsmanager:us-east-1:111122223333:secret:token-AbCdEf"]) && jsonencode(local.execution_statements[4].Resource) == jsonencode(["arn:aws:ssm:us-east-1:111122223333:parameter/other"])
    error_message = "Only these secrets can be read."
  }

  assert {
    condition     = jsonencode(local.execution_statements[5].Resource) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]) && jsonencode(local.execution_statements[5].Condition) == jsonencode({ StringLike = { "kms:ViaService" = ["secretsmanager.*.amazonaws.com", "ssm.*.amazonaws.com"] } })
    error_message = "Keys work only through the secret services."
  }

  assert {
    condition     = jsonencode([for statement in local.job_statements["daily"] : statement.Sid]) == jsonencode(["UseFilesMyFiles", "UseFilesSee", "OpenShell"]) && jsonencode(local.job_statements["daily"][0].Action) == jsonencode(["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"]) && jsonencode(local.job_statements["daily"][1].Action) == jsonencode(["elasticfilesystem:ClientMount"]) && jsonencode(local.job_statements["daily"][0].Condition) == jsonencode({ StringEquals = { "elasticfilesystem:AccessPointArn" = ["arn:aws:elasticfilesystem:us-east-1:111122223333:access-point/fsap-0123456789abcdef0"] } })
    error_message = "The code reaches only its folders."
  }
}

run "sidecar" {
  state_key = "sidecar"
  command   = apply

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", vcpus = 0.75, memory_mib = 1536, sidecars = { proxy = { image = "public.ecr.aws/x/proxy:1", vcpus = 0.25, memory_mib = 512, command = ["p"], environment = { C = "3" }, secrets = { S = "arn:aws:ssm:us-east-1:111122223333:parameter/s" } } } } }
  }

  assert {
    condition     = jsonencode([for container in jsondecode(aws_batch_job_definition.this["daily"].ecs_properties).taskProperties[0].containers : [container.name, container.essential]]) == jsonencode([["main", true], ["proxy", false]]) && jsondecode(aws_batch_job_definition.this["daily"].ecs_properties).taskProperties[0].containers[1].logConfiguration.options["awslogs-stream-prefix"] == "daily-proxy" && jsondecode(aws_batch_job_definition.this["daily"].ecs_properties).taskProperties[0].containers[1].readonlyRootFilesystem
    error_message = "Both containers must be there."
  }

  assert {
    condition     = jsondecode(aws_batch_job_definition.this["daily"].ecs_properties).taskProperties[0].taskRoleArn == "arn:aws:iam::111122223333:role/mocked" && jsondecode(aws_batch_job_definition.this["daily"].ecs_properties).taskProperties[0].executionRoleArn == "arn:aws:iam::111122223333:role/mocked" && aws_batch_job_definition.this["daily"].container_properties == null
    error_message = "The job must have its roles."
  }

  assert {
    condition     = contains(flatten([for statement in local.execution_statements : statement.Resource]), "arn:aws:ssm:us-east-1:111122223333:parameter/s") && local.repository_arns == ["arn:aws:ecr:us-east-1:111122223333:repository/shop/reports"]
    error_message = "Secrets of sidecars can be read, and public images need no rights."
  }
}

run "many_nodes" {
  state_key = "many_nodes"
  command   = apply

  override_data {
    target = data.aws_subnet.this["servers:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["servers:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { servers = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" } }
    job_queues           = { main = { compute_environments = ["servers"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", nodes = 4, gpus = 1 } }
  }

  assert {
    condition     = aws_batch_job_definition.this["daily"].type == "multinode" && jsondecode(aws_batch_job_definition.this["daily"].node_properties).numNodes == 4 && jsondecode(aws_batch_job_definition.this["daily"].node_properties).mainNode == 0 && jsondecode(aws_batch_job_definition.this["daily"].node_properties).nodeRangeProperties[0].targetNodes == "0:3" && jsondecode(aws_batch_job_definition.this["daily"].node_properties).nodeRangeProperties[0].container.resourceRequirements[2].type == "GPU" && jsondecode(aws_batch_job_definition.this["daily"].node_properties).nodeRangeProperties[0].container.jobRoleArn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "All four nodes run the container."
  }
}

run "fair_queue" {
  state_key = "fair_queue"
  command   = apply

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["cheap:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["cheap:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }, cheap = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], spot = true } }
    scheduling_policies  = { teams = { weights = { a = 0.5, "b*" = 4 }, decay_seconds = 7200, reserve_percent = 10 } }
    job_queues           = { main = { compute_environments = ["cheap", "main"], priority = 9, scheduling_policy = "teams", enabled = false, cancel_stuck_after = { no_capacity = 600, too_big = 700, wrong_requirements = 86400 } } }
  }

  assert {
    condition     = aws_batch_scheduling_policy.this["teams"].name == "shop-prod-reports-teams" && aws_batch_scheduling_policy.this["teams"].fair_share_policy[0].share_decay_seconds == 7200 && aws_batch_scheduling_policy.this["teams"].fair_share_policy[0].compute_reservation == 10 && { for share in aws_batch_scheduling_policy.this["teams"].fair_share_policy[0].share_distribution : share.share_identifier => share.weight_factor } == { a = 0.5, "b*" = 4 }
    error_message = "The weights must reach AWS."
  }

  assert {
    condition     = aws_batch_job_queue.this["main"].scheduling_policy_arn == "arn:aws:batch:us-east-1:111122223333:scheduling-policy/mocked" && aws_batch_job_queue.this["main"].state == "DISABLED" && aws_batch_job_queue.this["main"].priority == 9 && jsonencode([for order in aws_batch_job_queue.this["main"].compute_environment_order : order.order]) == jsonencode([0, 1])
    error_message = "The queue uses the policy."
  }

  assert {
    condition     = { for action in aws_batch_job_queue.this["main"].job_state_time_limit_action : action.reason => action.max_time_seconds } == { "CAPACITY:INSUFFICIENT_INSTANCE_CAPACITY" = 600, "MISCONFIGURATION:COMPUTE_ENVIRONMENT_MAX_RESOURCE" = 700, "MISCONFIGURATION:JOB_RESOURCE_REQUIREMENT" = 86400 } && alltrue([for action in aws_batch_job_queue.this["main"].job_state_time_limit_action : action.action == "CANCEL" && action.state == "RUNNABLE"])
    error_message = "Stuck jobs must be cancelled."
  }
}

run "starts_on" {
  state_key = "starts"
  command   = apply

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", parameters = { day = "today" } } }
    schedules       = { night = { expression = "cron(0 2 * * ? *)", timezone = "Europe/Dublin", job_queue = "main", job_definition = "daily", command = ["x"], environment = { A = "1" }, parameters = { day = "d" }, array_size = 5, retry = { max_age_seconds = 60, max_attempts = 0 } } }
    events = {
      file  = { pattern = "{\"source\":[\"aws.s3\"]}", job_queue = "main", job_definition = "daily", environment_from_event = { KEY = "$.detail.object.key" }, parameters_from_event = { day = "$.time" }, attempts = 2, array_size = 3 }
      plain = { pattern = "{\"source\":[\"shop\"]}", bus_name = "shop", job_queue = "main", job_definition = "daily", enabled = false }
    }
    dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:failed", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
    start_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    alarms            = { create = true }
  }

  assert {
    condition     = aws_scheduler_schedule.this["night"].target[0].arn == "arn:aws:scheduler:::aws-sdk:batch:submitJob" && aws_scheduler_schedule.this["night"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_scheduler_schedule.this["night"].schedule_expression_timezone == "Europe/Dublin" && aws_scheduler_schedule.this["night"].group_name == "shop-prod-reports-batch" && aws_scheduler_schedule.this["night"].state == "ENABLED" && aws_scheduler_schedule.this["night"].target[0].dead_letter_config[0].arn == "arn:aws:sqs:us-east-1:111122223333:failed" && aws_scheduler_schedule.this["night"].target[0].retry_policy[0].maximum_event_age_in_seconds == 60 && aws_scheduler_schedule.this["night"].target[0].retry_policy[0].maximum_retry_attempts == 0
    error_message = "The schedule must be complete."
  }

  assert {
    condition     = jsondecode(aws_scheduler_schedule.this["night"].target[0].input).JobQueue == "arn:aws:batch:us-east-1:111122223333:job-queue/mocked" && jsondecode(aws_scheduler_schedule.this["night"].target[0].input).JobDefinition == "arn:aws:batch:us-east-1:111122223333:job-definition/mocked:3" && jsondecode(aws_scheduler_schedule.this["night"].target[0].input).ArrayProperties.Size == 5 && jsondecode(aws_scheduler_schedule.this["night"].target[0].input).Parameters.day == "d" && jsonencode(jsondecode(aws_scheduler_schedule.this["night"].target[0].input).ContainerOverrides) == jsonencode({ Command = ["x"], Environment = [{ Name = "A", Value = "1" }] }) && !contains(keys(jsondecode(aws_scheduler_schedule.this["night"].target[0].input)), "ShareIdentifier")
    error_message = "The schedule starts the job with its changes."
  }

  assert {
    condition     = aws_cloudwatch_event_target.start["file"].input_transformer[0].input_template == "{\"ContainerOverrides\":{\"Environment\":[{\"Name\":\"KEY\",\"Value\":\"<e0>\"}]},\"Parameters\":{\"day\":\"<p0>\"}}" && aws_cloudwatch_event_target.start["file"].input_transformer[0].input_paths == tomap({ e0 = "$.detail.object.key", p0 = "$.time" })
    error_message = "The event must be passed on."
  }

  assert {
    condition     = aws_cloudwatch_event_target.start["file"].batch_target[0].job_attempts == 2 && aws_cloudwatch_event_target.start["file"].batch_target[0].array_size == 3 && aws_cloudwatch_event_target.start["file"].batch_target[0].job_definition == "arn:aws:batch:us-east-1:111122223333:job-definition/mocked:3" && aws_cloudwatch_event_target.start["file"].dead_letter_config[0].arn == "arn:aws:sqs:us-east-1:111122223333:failed" && aws_cloudwatch_event_target.start["file"].retry_policy[0].maximum_event_age_in_seconds == 3600
    error_message = "The target must be complete."
  }

  assert {
    condition     = aws_cloudwatch_event_target.start["plain"].input == "{}" && length(aws_cloudwatch_event_target.start["plain"].input_transformer) == 0 && aws_cloudwatch_event_rule.start["plain"].event_bus_name == "shop" && aws_cloudwatch_event_rule.start["plain"].state == "DISABLED" && aws_cloudwatch_event_rule.start["file"].name == "shop-prod-reports-batch-start-file"
    error_message = "A plain event starts the job without changes."
  }

  assert {
    condition     = jsonencode([for statement in local.start_statements : statement.Sid]) == jsonencode(["StartJobs", "ReadSchedules", "KeepFailedStarts", "EncryptFailedStarts"]) && jsonencode(local.start_statements[0].Resource) == jsonencode(["arn:aws:batch:us-east-1:111122223333:job-queue/mocked", "arn:aws:batch:us-east-1:111122223333:job-definition/mocked:*"]) && jsonencode(local.start_statements[0].Action) == jsonencode(["batch:SubmitJob"])
    error_message = "The role may start only this job in this queue."
  }

  assert {
    condition     = jsonencode(local.start_trust["scheduler.amazonaws.com"]) == jsonencode({ source_accounts = ["111122223333"], source_arns = ["arn:aws:scheduler:us-east-1:111122223333:schedule-group/shop-prod-reports-batch"] }) && jsonencode(local.start_trust["events.amazonaws.com"].source_arns) == jsonencode(["arn:aws:events:us-east-1:111122223333:rule/*shop-prod-reports-batch-start-*"])
    error_message = "Only the schedules and rules of the module may use the role."
  }

  assert {
    condition     = jsonencode(keys(local.alarms)) == jsonencode(["file_not_started", "main_failed_jobs", "main_slow_start", "plain_not_started", "schedules_failed"]) && jsonencode(local.alarms["plain_not_started"].dimensions) == jsonencode({ RuleName = "shop-prod-reports-batch-start-plain", EventBusName = "shop" }) && jsonencode(local.alarms["schedules_failed"].dimensions) == jsonencode({ ScheduleGroup = "shop-prod-reports-batch" })
    error_message = "Starts have alarms."
  }
}

run "starts_off" {
  state_key = "starts"
  command   = apply

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  assert {
    condition     = length(aws_scheduler_schedule.this) == 0 && length(aws_cloudwatch_event_rule.start) == 0 && length(module.start_role) == 0 && aws_batch_job_queue.this["main"].name == "shop-prod-reports-main"
    error_message = "The starts go and the queue stays."
  }
}

run "schedule_with_share" {
  state_key = "schedule_with_share"
  command   = apply

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    scheduling_policies = { teams = {} }
    job_queues          = { main = { compute_environments = ["main"], scheduling_policy = "teams" } }
    schedules           = { night = { expression = "rate(1 day)", job_queue = "main", job_definition = "daily", share_identifier = "a", enabled = false } }
  }

  assert {
    condition     = jsondecode(aws_scheduler_schedule.this["night"].target[0].input).ShareIdentifier == "a" && !contains(keys(jsondecode(aws_scheduler_schedule.this["night"].target[0].input)), "ContainerOverrides") && aws_scheduler_schedule.this["night"].state == "DISABLED"
    error_message = "The share must be sent."
  }
}

run "alarms_and_alerts" {
  state_key = "alarms"
  command   = apply

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    job_queues           = { main = { compute_environments = ["main"] }, other = { compute_environments = ["main"] } }
    alarms               = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alarms", disabled = ["other_failed_jobs"], thresholds = { main_failed_jobs = 5, main_long_jobs = 1000 } }
    alerts               = { all = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alarms" }, done = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alarms", events = ["succeeded", "running"], job_queues = ["other"], enabled = false } }
  }

  assert {
    condition     = jsonencode(keys(local.alarms)) == jsonencode(["main_failed_jobs", "main_long_jobs", "main_slow_start", "other_slow_start"]) && local.alarms["main_failed_jobs"].threshold == 5 && local.alarms["main_failed_jobs"].namespace == "AWS/Batch" && local.alarms["main_failed_jobs"].metric_name == "JobsMovedToFailed" && jsonencode(local.alarms["main_failed_jobs"].dimensions) == jsonencode({ JobQueueName = "shop-prod-reports-main" }) && local.alarms["main_slow_start"].threshold == 900000 && local.alarms["main_long_jobs"].threshold == 1000 && length(output.alarm_arns) == 4
    error_message = "The alarms must fit the choice."
  }

  assert {
    condition     = jsonencode(keys(aws_cloudwatch_event_rule.alert)) == jsonencode(["all-jobs", "all-queue", "done-jobs"]) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["all-jobs"].event_pattern).detail.status) == jsonencode(["FAILED"]) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["all-queue"].event_pattern).detail-type) == jsonencode(["Batch Job Queue Blocked"]) && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["done-jobs"].event_pattern).detail) == jsonencode({ jobQueue = ["arn:aws:batch:us-east-1:111122223333:job-queue/mocked"], status = ["RUNNING", "SUCCEEDED"] }) && aws_cloudwatch_event_rule.alert["done-jobs"].state == "DISABLED"
    error_message = "The rules must match only these queues."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["all-jobs"].arn == "arn:aws:sns:us-east-1:111122223333:alarms" && strcontains(aws_cloudwatch_event_target.alert["all-queue"].input_transformer[0].input_template, "blocks the queue")
    error_message = "The message must reach the topic."
  }
}

run "alarms_and_alerts_off" {
  state_key = "alarms"
  command   = apply

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  assert {
    condition     = length(local.alarms) == 0 && length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "They must go."
  }
}

run "own_roles" {
  state_key = "own_roles"
  command   = apply

  override_data {
    target = data.aws_subnet.this["servers:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["servers:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { servers = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" } }
    job_queues           = { main = { compute_environments = ["servers"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", role = { arn = "arn:aws:iam::111122223333:role/code" } } }
    execution_role       = { arn = "arn:aws:iam::111122223333:role/start" }
    server_role          = { arn = "arn:aws:iam::111122223333:role/path/servers" }
  }

  assert {
    condition     = jsondecode(aws_batch_job_definition.this["daily"].container_properties).jobRoleArn == "arn:aws:iam::111122223333:role/code" && jsondecode(aws_batch_job_definition.this["daily"].container_properties).executionRoleArn == "arn:aws:iam::111122223333:role/start" && aws_iam_instance_profile.this["ec2"].role == "servers" && length(module.job_role) + length(module.execution_role) + length(module.server_role) == 0
    error_message = "Own roles must be used and none created."
  }
}

run "aws_key" {
  state_key = "aws_key"
  command   = apply

  override_data {
    target = data.aws_subnet.this["servers:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["servers:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    encryption           = "aws_key"
    kms_key_arn          = null
    compute_environments = { servers = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" } }
    job_queues           = { main = { compute_environments = ["servers"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", secrets = { S = "arn:aws:ssm:us-east-1:111122223333:parameter/s" } } }
    schedules            = { night = { expression = "rate(1 day)", job_queue = "main", job_definition = "daily" } }
  }

  assert {
    condition     = aws_launch_template.this["servers"].block_device_mappings[0].ebs[0].encrypted == "true" && aws_launch_template.this["servers"].block_device_mappings[0].ebs[0].kms_key_id == null && aws_scheduler_schedule.this["night"].kms_key_arn == null && length(data.aws_kms_key.this) == 0 && length(local.start_statements) == 1 && length(local.secret_keys) == 0
    error_message = "AWS keys are used and the disk stays encrypted."
  }
}

run "null_inputs" {
  state_key = "null_inputs"
  command   = apply

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    tags                      = null
    eks_cluster               = null
    scheduling_policies       = null
    schedules                 = null
    events                    = null
    dead_letter_queue         = null
    logs                      = null
    execution_role            = null
    execution_policy_arns     = null
    execution_inline_policies = null
    secrets_kms_key_arns      = null
    server_role               = null
    server_policy_arns        = null
    session_manager           = null
    start_policy_arns         = null
    permissions_boundary_arn  = null
    alarms                    = null
    alerts                    = null
    encryption                = null
    compute_environments      = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = null, max_vcpus = null, spot = null, enabled = null, instance_types = null, min_vcpus = null, image_id = null, user_data = null, root_disk = null, update = null, one_zone = null, public_ips = null, gpu = null, detailed_monitoring = null } }
    job_queues                = { main = { compute_environments = ["main"], priority = null, scheduling_policy = null, cancel_stuck_after = null, enabled = null } }
    job_definitions           = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = null, command = null, vcpus = null, memory_mib = null, volumes = null, sidecars = null, nodes = null, timeout_seconds = null, attempts = null, retry_rules = null, role = null, user = null, run_as_non_root = null, architecture = null } }
  }

  assert {
    condition     = aws_batch_compute_environment.this["main"].compute_resources[0].type == "FARGATE" && aws_batch_job_definition.this["daily"].timeout[0].attempt_duration_seconds == 3600 && jsondecode(aws_batch_job_definition.this["daily"].container_properties).runtimePlatform.cpuArchitecture == "ARM64" && local.job_sizes["daily"].vcpus == 0.25 && local.job_sizes["daily"].memory_mib == 512
    error_message = "Null must behave like leaving the input out."
  }
}

run "largest_values" {
  state_key = "largest_values"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], max_vcpus = 100000 } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", vcpus = 32, memory_mib = 249856, ephemeral_storage_gib = 200, attempts = 10, scheduling_priority = 9999 } }
  }

  assert {
    condition     = local.container_specs["daily"][0].vcpus == 32
    error_message = "The largest size must work."
  }
}

run "smallest_values" {
  state_key = "smallest_values"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", vcpus = 0.25, memory_mib = 512, ephemeral_storage_gib = 21, timeout_seconds = 60 } }
  }

  assert {
    condition     = local.container_specs["daily"][0].vcpus == 0.25
    error_message = "The smallest size must work."
  }
}

run "long_names" {
  state_key = "long_names"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    name       = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
    job_queues = { qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq = { compute_environments = ["main"] } }
    events     = { eeeeeeeeeeeeeeeeee = { pattern = "{\"source\":[\"x\"]}", job_queue = "qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq", job_definition = "daily" } }
    alerts     = { aaaaaaaaaaaaaaaaaa = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alarms" } }
  }

  assert {
    condition     = alltrue([for rule in concat(values(aws_cloudwatch_event_rule.start), values(aws_cloudwatch_event_rule.alert)) : length(rule.name) <= 64]) && length(local.short_name) == 32
    error_message = "Names must fit."
  }
}

run "china" {
  state_key = "china"
  command   = apply

  providers = {
    aws = aws.china
  }

  override_data {
    target = data.aws_subnet.this["servers:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["servers:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    kms_key_arn          = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    compute_environments = { servers = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" } }
    job_queues           = { main = { compute_environments = ["servers"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.cn-north-1.amazonaws.com.cn/shop:1", runs_on = "ec2" } }
    schedules            = { night = { expression = "rate(1 day)", job_queue = "main", job_definition = "daily" } }
  }

  assert {
    condition     = local.repository_arns == ["arn:aws-cn:ecr:cn-north-1:111122223333:repository/shop"] && aws_scheduler_schedule.this["night"].target[0].arn == "arn:aws-cn:scheduler:::aws-sdk:batch:submitJob" && startswith(local.server_policy_arns[0], "arn:aws-cn:")
    error_message = "The partition must be right."
  }
}

run "one_zone_allowed" {
  state_key = "one_zone_allowed"
  command   = plan

  variables {
    compute_environments = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], one_zone = true } }
  }

  assert {
    condition     = length(data.aws_subnet.this) == 2
    error_message = "One zone must work when it is asked for."
  }
}

run "public_servers_allowed" {
  state_key = "public_servers_allowed"
  command   = plan

  providers = {
    aws = aws.public_subnets
  }

  variables {
    compute_environments = { servers = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", public_ips = true, one_zone = true } }
    job_queues           = {}
    job_definitions      = {}
  }

  assert {
    condition     = data.aws_subnet.this["servers:0"].map_public_ip_on_launch
    error_message = "Public subnets must work when they are asked for."
  }
}

run "refuses_application" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    application = "-shop"
  }

  expect_failures = [var.application]
}

run "refuses_environment" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "refuses_name" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "refuses_long_name" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    name = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
  }

  expect_failures = [var.name]
}

run "refuses_many_tags" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "refuses_aws_tags" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "refuses_encryption" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "refuses_key_alias" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_missing_key" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_boundary" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "refuses_environment_label" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { X = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_kind" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "lambda" } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_eks_without_cluster" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "eks" } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_subnets" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = [], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_security_groups" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001"], security_group_ids = [] } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_vcpus" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", min_vcpus = 20 } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_server_settings_on_fargate" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], min_vcpus = 1 } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_instance_types" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", instance_types = ["Large"] } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_mixed_types" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", instance_types = ["default_arm64", "default_x86_64"] } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_image" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", image_id = "x" } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_plain_user_data" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", user_data = "#!/bin/bash" } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_price_without_spot" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", max_price_percent = 50 } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_small_disk" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", root_disk = { size = 8 } } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_update" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", update = { wait_minutes = 361 } } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_eks_arn" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    eks_cluster = { arn = "arn:aws:eks:us-east-1:111122223333:nodes", namespace = "batch-jobs", node_role_arn = "arn:aws:iam::111122223333:role/nodes" }
  }

  expect_failures = [var.eks_cluster]
}

run "refuses_eks_namespace" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    eks_cluster = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", namespace = "kube-system", node_role_arn = "arn:aws:iam::111122223333:role/nodes" }
  }

  expect_failures = [var.eks_cluster]
}

run "refuses_eks_role" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    eks_cluster = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", namespace = "batch-jobs", node_role_arn = "arn:aws:iam::111122223333:user/x" }
  }

  expect_failures = [var.eks_cluster]
}

run "refuses_policy_label" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    scheduling_policies = { X = {} }
  }

  expect_failures = [var.scheduling_policies]
}

run "refuses_policy_weight" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    scheduling_policies = { a = { weights = { b = 0 } } }
  }

  expect_failures = [var.scheduling_policies]
}

run "refuses_policy_decay" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    scheduling_policies = { a = { decay_seconds = 10 } }
  }

  expect_failures = [var.scheduling_policies]
}

run "refuses_queue_label" {
  state_key = "refuse"
  command   = plan

  variables {
    job_queues      = { X = { compute_environments = ["main"] } }
    job_definitions = {}
  }

  expect_failures = [var.job_queues]
}

run "refuses_queue_environment" {
  state_key = "refuse"
  command   = plan

  variables {
    job_queues      = { a = { compute_environments = ["none"] } }
    job_definitions = {}
  }

  expect_failures = [var.job_queues]
}

run "refuses_queue_mixed" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] }, servers = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" } }
    job_queues           = { a = { compute_environments = ["main", "servers"] } }
    job_definitions      = {}
  }

  expect_failures = [var.job_queues]
}

run "refuses_queue_priority" {
  state_key = "refuse"
  command   = plan

  variables {
    job_queues      = { a = { compute_environments = ["main"], priority = 1.5 } }
    job_definitions = {}
  }

  expect_failures = [var.job_queues]
}

run "refuses_queue_policy" {
  state_key = "refuse"
  command   = plan

  variables {
    job_queues      = { a = { compute_environments = ["main"], scheduling_policy = "x" } }
    job_definitions = {}
  }

  expect_failures = [var.job_queues]
}

run "refuses_queue_stuck" {
  state_key = "refuse"
  command   = plan

  variables {
    job_queues      = { a = { compute_environments = ["main"], cancel_stuck_after = { too_big = 60 } } }
    job_definitions = {}
  }

  expect_failures = [var.job_queues]
}

run "refuses_job_label" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { Daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1" } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_kind" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "x" } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_architecture" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", architecture = "x86" } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_image" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "a b" } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_fargate_size" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", vcpus = 1, memory_mib = 512 } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_fargate_size_with_sidecar" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", sidecars = { a = { image = "x", vcpus = 1, memory_mib = 100 } } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_server_size" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", vcpus = 0.5 } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_gpu_on_fargate" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", gpus = 1 } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_reserved_variable" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", environment = { AWS_BATCH_X = "1" } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_variable_twice" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", environment = { A = "1" }, secrets = { A = "arn:aws:ssm:us-east-1:111122223333:parameter/a" } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_plain_secret" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", secrets = { A = "password" } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_volume" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", volumes = { a = { path = "tmp" } } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_efs" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", volumes = { a = { path = "/a", efs = { file_system_arn = "fs-1", access_point_arn = "fsap-1" } } } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_sidecar_name" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", vcpus = 0.5, memory_mib = 1024, sidecars = { main = { image = "x", vcpus = 0.5, memory_mib = 1024 } } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_nodes_on_fargate" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", nodes = 2 } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_storage" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", ephemeral_storage_gib = 20 } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_public_ip_on_servers" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", public_ip = true } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_shell" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", execute_command = true } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_service_account" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", service_account = "x" } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_eks_rights" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "eks", managed_policy_arns = ["arn:aws:iam::aws:policy/x"] } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_timeout" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", timeout_seconds = 30 } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_attempts" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", attempts = 11 } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_retry_rule" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", retry_rules = [{ action = "retry" }] } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_priority" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", scheduling_priority = 10000 } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_role" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", role = { arn = "x" } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_role_with_policies" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", role = { arn = "arn:aws:iam::111122223333:role/x" }, inline_policies = { a = "{}" } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_policy" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", managed_policy_arns = ["x"] } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_schedule_label" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    schedules = { A = { expression = "rate(1 day)", job_queue = "main", job_definition = "daily" } }
  }

  expect_failures = [var.schedules]
}

run "refuses_schedule_expression" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    schedules = { a = { expression = "daily", job_queue = "main", job_definition = "daily" } }
  }

  expect_failures = [var.schedules]
}

run "refuses_schedule_job" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    schedules = { a = { expression = "rate(1 day)", job_queue = "main", job_definition = "none" } }
  }

  expect_failures = [var.schedules]
}

run "refuses_schedule_command" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", vcpus = 0.5, memory_mib = 1024, sidecars = { a = { image = "x", vcpus = 0.5, memory_mib = 1024 } } } }
    schedules       = { a = { expression = "rate(1 day)", job_queue = "main", job_definition = "daily", command = ["x"] } }
  }

  expect_failures = [var.schedules]
}

run "refuses_schedule_parameters" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    schedules = { a = { expression = "rate(1 day)", job_queue = "main", job_definition = "daily", parameters = { a = "1" } } }
  }

  expect_failures = [var.schedules]
}

run "refuses_schedule_array" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    schedules = { a = { expression = "rate(1 day)", job_queue = "main", job_definition = "daily", array_size = 1 } }
  }

  expect_failures = [var.schedules]
}

run "refuses_schedule_share" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    schedules = { a = { expression = "rate(1 day)", job_queue = "main", job_definition = "daily", share_identifier = "a" } }
  }

  expect_failures = [var.schedules]
}

run "refuses_schedule_missing_share" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    scheduling_policies = { t = {} }
    job_queues          = { main = { compute_environments = ["main"], scheduling_policy = "t" } }
    schedules           = { a = { expression = "rate(1 day)", job_queue = "main", job_definition = "daily" } }
  }

  expect_failures = [var.schedules]
}

run "refuses_schedule_retry" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    schedules = { a = { expression = "rate(1 day)", job_queue = "main", job_definition = "daily", retry = { max_age_seconds = 1 } } }
  }

  expect_failures = [var.schedules]
}

run "refuses_event_label" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    events = { A = { pattern = "{\"source\":[\"x\"]}", job_queue = "main", job_definition = "daily" } }
  }

  expect_failures = [var.events]
}

run "refuses_event_pattern" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    events = { a = { pattern = "x", job_queue = "main", job_definition = "daily" } }
  }

  expect_failures = [var.events]
}

run "refuses_event_job" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    events = { a = { pattern = "{\"source\":[\"x\"]}", job_queue = "none", job_definition = "daily" } }
  }

  expect_failures = [var.events]
}

run "refuses_event_fair_queue" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    scheduling_policies = { t = {} }
    job_queues          = { main = { compute_environments = ["main"], scheduling_policy = "t" } }
    events              = { a = { pattern = "{\"source\":[\"x\"]}", job_queue = "main", job_definition = "daily" } }
  }

  expect_failures = [var.events]
}

run "refuses_event_variables" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", vcpus = 0.5, memory_mib = 1024, sidecars = { a = { image = "x", vcpus = 0.5, memory_mib = 1024 } } } }
    events          = { a = { pattern = "{\"source\":[\"x\"]}", job_queue = "main", job_definition = "daily", environment_from_event = { A = "$.a" } } }
  }

  expect_failures = [var.events]
}

run "refuses_event_path" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    events = { a = { pattern = "{\"source\":[\"x\"]}", job_queue = "main", job_definition = "daily", environment_from_event = { A = "a" } } }
  }

  expect_failures = [var.events]
}

run "refuses_event_parameters" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    events = { a = { pattern = "{\"source\":[\"x\"]}", job_queue = "main", job_definition = "daily", parameters_from_event = { a = "$.a" } } }
  }

  expect_failures = [var.events]
}

run "refuses_event_attempts" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    events = { a = { pattern = "{\"source\":[\"x\"]}", job_queue = "main", job_definition = "daily", attempts = 11 } }
  }

  expect_failures = [var.events]
}

run "refuses_event_retry" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    events = { a = { pattern = "{\"source\":[\"x\"]}", job_queue = "main", job_definition = "daily", retry = { max_attempts = 186 } } }
  }

  expect_failures = [var.events]
}

run "refuses_fifo_dead_letter_queue" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:x.fifo" }
  }

  expect_failures = [var.dead_letter_queue]
}

run "refuses_retention" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    logs = { retention_in_days = 2 }
  }

  expect_failures = [var.logs]
}

run "refuses_execution_role" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    execution_role = { arn = "x" }
  }

  expect_failures = [var.execution_role]
}

run "refuses_execution_policy" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    execution_policy_arns = ["x"]
  }

  expect_failures = [var.execution_policy_arns]
}

run "refuses_execution_policy_name" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    execution_inline_policies = { start-containers = "{}" }
  }

  expect_failures = [var.execution_inline_policies]
}

run "refuses_secret_key" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    secrets_kms_key_arns = ["x"]
  }

  expect_failures = [var.secrets_kms_key_arns]
}

run "refuses_server_role" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    server_role = { arn = "x" }
  }

  expect_failures = [var.server_role]
}

run "refuses_server_policy" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    server_policy_arns = ["x"]
  }

  expect_failures = [var.server_policy_arns]
}

run "refuses_start_policy" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    start_policy_arns = ["x"]
  }

  expect_failures = [var.start_policy_arns]
}

run "refuses_alarm_topic" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarm_key" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarm_threshold" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    alarms = { thresholds = { main_failed_jobs = 0 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_alert_label" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:x" } }
  }

  expect_failures = [var.alerts]
}

run "refuses_alert_topic" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "refuses_alert_event" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:x", events = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "refuses_alert_queue" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:x", job_queues = ["x"] } }
  }

  expect_failures = [var.alerts]
}

run "refuses_disabled_key" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.key_disabled
  }

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = {}
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_wrong_key" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.key_wrong_spec
  }

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = {}
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_other_region" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.key_other_region
  }

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    job_definitions = {}
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_one_zone" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.public_subnets
  }

  expect_failures = [aws_batch_compute_environment.this]
}

run "refuses_public_servers" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["servers:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = true }
  }

  override_data {
    target = data.aws_subnet.this["servers:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = true }
  }

  variables {
    compute_environments = { servers = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [aws_batch_compute_environment.this]
}

run "refuses_old_eks_access" {
  state_key = "refuse"
  command   = plan

  providers = {
    aws = aws.old_eks
  }

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    eks_cluster = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", namespace = "batch-jobs", node_role_arn = "arn:aws:iam::111122223333:role/nodes" }
  }

  expect_failures = [data.aws_eks_cluster.this]
}

run "kubernetes_user_group_and_memory_disk" {
  state_key = "kubernetes_user_group"
  command   = apply

  override_data {
    target = data.aws_subnet.this["cluster:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["cluster:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { cluster = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "eks", detailed_monitoring = true } }
    eks_cluster          = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", namespace = "batch-jobs", node_role_arn = "arn:aws:iam::111122223333:role/nodes" }
    job_queues           = { main = { compute_environments = ["cluster"] } }
    job_definitions = {
      locked = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "eks", user = "1000:2000", run_as_non_root = true, memory_mib = 4096, volumes = { shm = { path = "/dev/shm", size_gib = 2, in_memory = true } } }
      plain  = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "eks", user = "1000", volumes = { scratch = { path = "/tmp" } } }
    }
  }

  assert {
    condition     = aws_batch_job_definition.this["locked"].eks_properties[0].pod_properties[0].containers[0].security_context[0].run_as_user == 1000 && aws_batch_job_definition.this["locked"].eks_properties[0].pod_properties[0].containers[0].security_context[0].run_as_group == 2000 && aws_batch_job_definition.this["locked"].eks_properties[0].pod_properties[0].containers[0].security_context[0].run_as_non_root
    error_message = "User, group and the ban on root must reach the pod."
  }

  assert {
    condition     = aws_batch_job_definition.this["locked"].eks_properties[0].pod_properties[0].volumes[0].empty_dir[0].medium == "Memory" && aws_batch_job_definition.this["locked"].eks_properties[0].pod_properties[0].volumes[0].empty_dir[0].size_limit == "2Gi"
    error_message = "The volume must be in memory."
  }

  assert {
    condition     = aws_batch_job_definition.this["plain"].eks_properties[0].pod_properties[0].containers[0].security_context[0].run_as_user == 1000 && aws_batch_job_definition.this["plain"].eks_properties[0].pod_properties[0].containers[0].security_context[0].run_as_group == null && aws_batch_job_definition.this["plain"].eks_properties[0].pod_properties[0].containers[0].security_context[0].run_as_non_root == null && coalesce(aws_batch_job_definition.this["plain"].eks_properties[0].pod_properties[0].volumes[0].empty_dir[0].medium, "disk") == "disk"
    error_message = "Without the new fields nothing is sent."
  }

  assert {
    condition     = aws_launch_template.this["cluster"].monitoring[0].enabled
    error_message = "Detailed monitoring must reach the template."
  }
}

run "refuses_monitoring_on_fargate" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], detailed_monitoring = true } }
    job_queues           = { main = { compute_environments = ["main"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1" } }
  }

  expect_failures = [var.compute_environments]
}

run "refuses_non_root_on_fargate" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    job_queues           = { main = { compute_environments = ["main"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", run_as_non_root = true } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_memory_disk_on_fargate" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["main:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["main:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { main = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    job_queues           = { main = { compute_environments = ["main"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", volumes = { shm = { path = "/dev/shm", size_gib = 1, in_memory = true } } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_memory_disk_larger_than_memory" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["cluster:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["cluster:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { cluster = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "eks" } }
    eks_cluster          = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", namespace = "batch-jobs", node_role_arn = "arn:aws:iam::111122223333:role/nodes" }
    job_queues           = { main = { compute_environments = ["cluster"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "eks", volumes = { shm = { path = "/dev/shm", size_gib = 3, in_memory = true } } } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_group_name_on_eks" {
  state_key = "refuse"
  command   = plan

  override_data {
    target = data.aws_subnet.this["cluster:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["cluster:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { cluster = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "eks" } }
    eks_cluster          = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", namespace = "batch-jobs", node_role_arn = "arn:aws:iam::111122223333:role/nodes" }
    job_queues           = { main = { compute_environments = ["cluster"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "eks", user = "1000:staff" } }
  }

  expect_failures = [var.job_definitions]
}

run "servers_defaults" {
  state_key = "servers_defaults"
  command   = apply

  override_data {
    target = data.aws_subnet.this["servers:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["servers:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { servers = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" } }
    job_queues           = { main = { compute_environments = ["servers"] } }
    job_definitions      = { daily = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2" } }
  }

  assert {
    condition     = aws_batch_compute_environment.this["servers"].compute_resources[0].instance_type == toset(["default_arm64"]) && aws_batch_compute_environment.this["servers"].compute_resources[0].type == "EC2" && aws_batch_compute_environment.this["servers"].compute_resources[0].min_vcpus == 0 && aws_launch_template.this["servers"].block_device_mappings[0].ebs[0].volume_size == 30
    error_message = "Servers are ARM, not Spot, none runs without jobs, and the disk has the size of the image."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_batch_job_definition.this["daily"].container_properties).resourceRequirements) == jsonencode([{ type = "VCPU", value = "1" }, { type = "MEMORY", value = "512" }])
    error_message = "A job on ec2 has one vCPU, the smallest that AWS takes there."
  }
}

run "servers_intel_and_arm" {
  state_key = "servers_intel_and_arm"
  command   = apply

  override_data {
    target = data.aws_subnet.this["intel:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["intel:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["arm:0"]
    values = { availability_zone = "us-east-1a", map_public_ip_on_launch = false }
  }

  override_data {
    target = data.aws_subnet.this["arm:1"]
    values = { availability_zone = "us-east-1b", map_public_ip_on_launch = false }
  }

  variables {
    compute_environments = { intel = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", instance_types = ["m7i", "g4dn.xlarge"] }, arm = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", instance_types = ["c7gd", "t4g.small"] } }
    job_queues           = { intel = { compute_environments = ["intel"] }, arm = { compute_environments = ["arm"] } }
    job_definitions      = { old = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", architecture = "x86_64" }, new = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", architecture = "arm64" }, any = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2" } }
    schedules            = { old = { expression = "rate(1 day)", job_queue = "intel", job_definition = "old" }, any = { expression = "rate(1 day)", job_queue = "intel", job_definition = "any" } }
    events               = { new = { pattern = "{\"source\":[\"x\"]}", job_queue = "arm", job_definition = "new" } }
  }

  assert {
    condition     = local.server_processors["intel"] == "x86_64" && local.server_processors["arm"] == "arm64" && length(aws_scheduler_schedule.this) == 2
    error_message = "Intel and ARM servers work side by side, each with its own queue."
  }
}

run "refuses_environment_mixed_families" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", instance_types = ["m7i", "m7g"] } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_gpu_on_arm" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", gpu = true } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_small_disk_on_ec2" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", root_disk = { size = 20 } } }
    job_queues           = {}
    job_definitions      = {}
  }

  expect_failures = [var.compute_environments]
}

run "refuses_environment_small_disk_on_eks" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "eks", root_disk = { size = 19 } } }
    job_queues           = {}
    job_definitions      = {}
    eks_cluster          = { arn = "arn:aws:eks:us-east-1:111122223333:cluster/shop-prod-main", namespace = "batch-jobs", node_role_arn = "arn:aws:iam::111122223333:role/nodes" }
  }

  expect_failures = [var.compute_environments]
}

run "refuses_queue_processors" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" }, b = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", instance_types = ["m7i"] } }
    job_queues           = { x = { compute_environments = ["a", "b"] } }
    job_definitions      = {}
  }

  expect_failures = [var.job_queues]
}

run "refuses_job_intel_on_arm_servers" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" } }
    job_queues           = { x = { compute_environments = ["a"] } }
    job_definitions      = { x = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", architecture = "x86_64" } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_arm_on_intel_servers" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { b = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", instance_types = ["m7i"] } }
    job_queues           = { x = { compute_environments = ["b"] } }
    job_definitions      = { x = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", architecture = "arm64" } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_job_memory_without_vcpus" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { x = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"] } }
    job_queues           = { x = { compute_environments = ["x"] } }
    job_definitions      = { x = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", memory_mib = 4096 } }
  }

  expect_failures = [var.job_definitions]
}

run "refuses_schedule_architecture" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" }, b = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", instance_types = ["m7i"] } }
    job_queues           = { a = { compute_environments = ["a"] }, b = { compute_environments = ["b"] } }
    job_definitions      = { x = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", architecture = "x86_64" } }
    schedules            = { x = { expression = "rate(1 day)", job_queue = "a", job_definition = "x" } }
  }

  expect_failures = [var.schedules]
}

run "refuses_event_architecture" {
  state_key = "refuse"
  command   = plan

  variables {
    compute_environments = { a = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2" }, b = { subnet_ids = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"], security_group_ids = ["sg-0a1b2c3d4e5f60001"], runs_on = "ec2", instance_types = ["m7i"] } }
    job_queues           = { a = { compute_environments = ["a"] }, b = { compute_environments = ["b"] } }
    job_definitions      = { x = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/reports:1", runs_on = "ec2", architecture = "x86_64" } }
    events               = { x = { pattern = "{\"source\":[\"x\"]}", job_queue = "a", job_definition = "x" } }
  }

  expect_failures = [var.events]
}
