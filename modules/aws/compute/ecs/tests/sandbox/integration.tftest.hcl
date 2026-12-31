provider "aws" {
  region = "us-east-1"
}

variables {
  application = "sbx-ecs"
  environment = "dev"
  name        = "it"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    cidr_block = "10.95.0.0/16"
    encryption = "aws_key"
    subnets    = { public = { type = "public", cidr_blocks = { us-east-1a = "10.95.0.0/24", us-east-1b = "10.95.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security_group"

  module {
    source = "../../network/security-group"
  }

  variables {
    description = "ECS sandbox test"
    vpc_id      = run.setup_vpc.id
    egress      = { all = { cidr_ipv4 = "0.0.0.0/0", protocol = "-1", description = "Images and AWS APIs" } }
  }
}

run "setup_key" {
  state_key = "key"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    service_principals = {
      fargate = {
        service            = "fargate.amazonaws.com"
        actions            = ["kms:GenerateDataKeyWithoutPlaintext", "kms:CreateGrant"]
        encryption_context = { "aws:ecs:clusterAccount" = split(":", run.setup_security_group.arn)[4], "aws:ecs:clusterName" = "sbx-ecs-dev-it" }
        grant_operations   = ["Decrypt"]
      }
    }

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:log-group:/aws/ecs/*sbx-ecs-dev-it/*"] }]
      }
    }
  }
}

run "services" {
  state_key = "ecs"

  variables {
    kms_key_arn = run.setup_key.arn
    network     = { subnet_ids = run.setup_vpc.subnet_ids["public"], security_group_ids = [run.setup_security_group.id] }
    cluster     = { container_insights = "basic", shell_logs = true }

    services = {
      web = {
        image        = "public.ecr.aws/docker/library/busybox:stable"
        port         = 8080
        command      = ["httpd", "-f", "-p", "8080"]
        read_only    = false
        shell_access = true
        health_check = { command = ["CMD-SHELL", "nc -z localhost 8080"], start_period_seconds = 10 }
        network      = { public_ip = true }
        volumes      = { data = { ebs = { size_gib = 1 } } }
        mounts       = { data = { path = "/data" } }
        copies       = { min = 1, max = 2 }
        scaling      = { forecast = "watch", forecast_lead_seconds = 600, only_add = true }
        release      = { type = "blue_green", keep_old_minutes = 0, wait_until_done = true, hooks = { check = { stages = ["before_traffic"], pause = { timeout_minutes = 1, on_timeout = "continue" } } } }
      }
      worker = {
        image   = "public.ecr.aws/docker/library/busybox:stable"
        command = ["sleep", "3600"]
        network = { public_ip = true }
        copies  = { min = 0, max = 1 }
        scaling = { queue = { name = "sbx-ecs-none", messages_per_copy = 1 } }
      }
    }

    alarms = { create = true, thresholds = { web_running_copies = 1 } }
  }

  assert {
    condition     = aws_ecs_service.terraform["web"].wait_for_steady_state && startswith(output.service_arns["web"], "arn:")
    error_message = "A copy must run on Fargate with your key, a volume and logs."
  }

  assert {
    condition     = length(aws_appautoscaling_policy.queue["worker"].alarm_arns) == 2
    error_message = "AWS must accept the expression for a queue with 0 copies."
  }

  assert {
    condition     = startswith(aws_appautoscaling_policy.forecast["web"].arn, "arn:") && startswith(aws_appautoscaling_policy.cpu["web"].arn, "arn:")
    error_message = "AWS must accept the forecast with its lead time, and scaling that only adds copies."
  }
}

run "new_release_and_schedules" {
  state_key = "ecs"

  variables {
    kms_key_arn = run.setup_key.arn
    network     = { subnet_ids = run.setup_vpc.subnet_ids["public"], security_group_ids = [run.setup_security_group.id] }
    cluster     = { container_insights = "basic", shell_logs = true }

    services = {
      web = {
        image     = "public.ecr.aws/docker/library/busybox:stable"
        port      = 8080
        command   = ["httpd", "-f", "-p", "8080", "-h", "/tmp"]
        read_only = false
        network   = { public_ip = true }
        volumes   = { data = { ebs = { size_gib = 1 } } }
        mounts    = { data = { path = "/data" } }
        copies    = { min = 1, max = 2 }
        scaling   = { paused = true, schedules = { yearly = { expression = "cron(0 0 1 1 ? *)", start_time = "2040-01-01T00:00:00Z", end_time = "2042-01-01T00:00:00Z", min = 1, max = 1 } } }
        release   = { wait_until_done = true }
      }
    }
  }

  assert {
    condition     = output.service_arns["web"] == run.services.service_arns["web"]
    error_message = "The service must stay the same without the hook and blue/green."
  }

  assert {
    condition     = aws_appautoscaling_target.scheduled["web"].min_capacity == 1 && aws_appautoscaling_target.scheduled["web"].max_capacity == 2
    error_message = "The target for schedules must take over."
  }

  assert {
    condition     = aws_appautoscaling_target.scheduled["web"].suspended_state[0].scheduled_scaling_suspended && startswith(aws_appautoscaling_scheduled_action.this["web/yearly"].arn, "arn:")
    error_message = "The scaling must be paused, and AWS must accept a schedule with a start and an end."
  }
}

run "setup_servers" {
  state_key = "own_servers"

  module {
    source = "../ec2"
  }

  variables {
    name               = "servers"
    tags               = { AmazonECSManaged = "true" }
    instance_type      = "t4g.small"
    encryption         = "aws_key"
    security_group_ids = [run.setup_security_group.id]
    scaling            = { cpu = 0 }
    group              = { subnet_ids = run.setup_vpc.subnet_ids["public"], min_size = 0, max_size = 1, wait_for_capacity = "0" }
  }
}

run "servers" {
  state_key = "ecs"

  variables {
    kms_key_arn     = run.setup_key.arn
    network         = { subnet_ids = run.setup_vpc.subnet_ids["public"], security_group_ids = [run.setup_security_group.id] }
    cluster         = { container_insights = "basic", shell_logs = true }
    managed_servers = { general = { subnet_ids = run.setup_vpc.subnet_ids["public"], security_group_ids = [run.setup_security_group.id], public_ips = true, idle_seconds = 0 } }
    own_servers     = { fleet = { auto_scaling_group_arn = run.setup_servers.arn } }

    daemons = {
      agent = {
        image                = "public.ecr.aws/docker/library/busybox:stable"
        command              = ["sleep", "3600"]
        drop_capabilities    = ["ALL"]
        temp_folders         = { "/tmp" = 16 }
        limits               = { nofile = { soft = 1024, hard = 4096 } }
        stop_timeout_seconds = 10
        restart              = { after_seconds = 60, ignored_exit_codes = [0] }
      }
    }

    services = {
      jobs = {
        image     = "public.ecr.aws/docker/library/busybox:stable"
        command   = ["sleep", "3600"]
        capacity  = { fleet = {} }
        placement = { pack_by = "memory", only_on = ["attribute:ecs.instance-type =~ t4g.*"] }
        copies    = { min = 0, max = 1 }
        scaling   = { queue = { name = "sbx-ecs-none", messages_per_copy = 1 } }
      }
    }
  }

  assert {
    condition     = aws_ecs_daemon.this["agent"].status == "ACTIVE" && startswith(output.arn, "arn:")
    error_message = "AWS must accept the managed servers and the daemon."
  }

  assert {
    condition     = aws_ecs_daemon_task_definition.this["agent"].status == "ACTIVE" && startswith(output.service_arns["jobs"], "arn:")
    error_message = "AWS must accept the limits of the daemon, and the placement of the service on own servers."
  }
}
