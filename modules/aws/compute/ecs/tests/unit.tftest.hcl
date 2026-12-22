mock_provider "aws" {
  mock_resource "aws_ecs_cluster" {
    defaults = {
      id   = "arn:aws:ecs:us-east-1:111122223333:cluster/shop-dev-platform"
      arn  = "arn:aws:ecs:us-east-1:111122223333:cluster/shop-dev-platform"
      name = "shop-dev-platform"
    }
  }

  mock_resource "aws_ecs_service" {
    defaults = {
      id   = "arn:aws:ecs:us-east-1:111122223333:service/shop-dev-platform/shop-dev-platform-api"
      name = "shop-dev-platform-api"
    }
  }

  mock_resource "aws_ecs_task_definition" {
    defaults = {
      arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/shop-dev-platform-api:1"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/shop-dev-platform-api-task"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id = "sg-0123456789abcdef0"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/ecs/shop-dev-platform/api:*"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-platform-api_cpu_utilization"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
      name   = "us-east-1"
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
      key_id         = "1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
      multi_region   = false
    }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "platform"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  services = {
    api = {
      task = {
        cpu    = 512
        memory = 1024
        containers = {
          app = {
            image       = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/api:1.4.0"
            ports       = [8080]
            environment = { LOG_LEVEL = "info" }
            secrets     = { DB_PASSWORD = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/dev/db-AbCdEf" }
          }
        }
      }
      network = {
        vpc_id     = "vpc-0123456789abcdef0"
        subnet_ids = ["subnet-0123456789abcdef0", "subnet-0fedcba9876543210"]
        egress = [{
          port                         = 443
          referenced_security_group_id = "sg-0fedcba9876543210"
        }]
      }
    }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_ecs_cluster.this.name == "shop-dev-platform"
    error_message = "The cluster must be named <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_ecs_service.this["api"].name == "shop-dev-platform-api" && aws_ecs_service.this["api"].desired_count == 2
    error_message = "The service must be named <cluster>-<key> and default to 2 tasks."
  }

  assert {
    condition     = aws_ecs_service.this["api"].enable_execute_command == false && aws_ecs_service.this["api"].propagate_tags == "SERVICE"
    error_message = "Exec must default to off and tags must propagate from the service."
  }

  assert {
    condition     = aws_ecs_task_definition.this["api"].network_mode == "awsvpc" && aws_ecs_task_definition.this["api"].skip_destroy == true
    error_message = "The task definition must be awsvpc and retain old revisions."
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this["api"].container_definitions)[0].readonlyRootFilesystem == true
    error_message = "Containers must default to a read-only root filesystem."
  }

  assert {
    condition     = jsondecode(aws_ecs_task_definition.this["api"].container_definitions)[0].secrets[0].valueFrom == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop/dev/db-AbCdEf"
    error_message = "Secrets must be passed by ARN."
  }

  assert {
    condition     = length(aws_security_group.this["api"].egress) == 1
    error_message = "Only the listed egress rule must be created (default deny)."
  }

  assert {
    condition     = aws_cloudwatch_log_group.exec["this"].name == "/ecs/shop-dev-platform/exec" && aws_cloudwatch_log_group.service["api"].name == "/ecs/shop-dev-platform/api"
    error_message = "Log groups must be /ecs/<rendered>/exec and /ecs/<rendered>/<key>."
  }

  assert {
    condition     = length(module.alarms.alarm_arns) == 0
    error_message = "Alarms must be off by default."
  }
}

run "exec_and_fixed_strategy" {
  command = apply

  variables {
    capacity = {
      fargate_spot = true
      default_strategy = [
        { provider = "FARGATE", weight = 1, base = 1 },
        { provider = "FARGATE_SPOT", weight = 3 },
      ]
    }
    services = {
      api = {
        task = {
          containers = {
            app = {
              image                    = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/api:1.4.0"
              readonly_root_filesystem = false
            }
          }
        }
        network = {
          vpc_id     = "vpc-0123456789abcdef0"
          subnet_ids = ["subnet-0123456789abcdef0"]
        }
        exec = true
      }
    }
  }

  assert {
    condition     = aws_ecs_service.this["api"].enable_execute_command == true
    error_message = "exec = true must turn on ECS Exec for the service."
  }

  assert {
    condition     = aws_ecs_cluster.this.configuration[0].execute_command_configuration[0].logging == "OVERRIDE"
    error_message = "Exec logging must be OVERRIDE to the module's exec log group."
  }

  assert {
    condition     = length(aws_ecs_task_definition.this["api"].container_definitions) > 0 && length(aws_iam_role_policy.task) == 1
    error_message = "Exec must add the task role's exec policy."
  }
}

run "alarms_on" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-alerts"
      disabled      = ["api_memory_utilization"]
      thresholds    = { api_cpu_utilization = 70 }
    }
  }

  assert {
    condition     = length(module.alarms.alarm_names) == 1 && contains(keys(module.alarms.alarm_names), "api_cpu_utilization")
    error_message = "Only the CPU alarm must remain after disabling memory."
  }
}

run "rejects_invalid_environment" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "rejects_alias_key" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-ecs"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_bad_cpu_memory_pair" {
  command = plan

  variables {
    services = {
      api = {
        task = {
          cpu    = 256
          memory = 4096
          containers = {
            app = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/api:1.4.0" }
          }
        }
        network = {
          vpc_id     = "vpc-0123456789abcdef0"
          subnet_ids = ["subnet-0123456789abcdef0"]
        }
      }
    }
  }

  expect_failures = [var.services]
}

run "rejects_exec_on_read_only_root" {
  command = plan

  variables {
    services = {
      api = {
        task = {
          containers = {
            app = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/api:1.4.0" }
          }
        }
        network = {
          vpc_id     = "vpc-0123456789abcdef0"
          subnet_ids = ["subnet-0123456789abcdef0"]
        }
        exec = true
      }
    }
  }

  expect_failures = [var.services]
}

run "rejects_plain_secret_in_environment" {
  command = plan

  variables {
    services = {
      api = {
        task = {
          containers = {
            app = {
              image       = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/api:1.4.0"
              environment = { DB_PASSWORD = "hunter2" }
            }
          }
        }
        network = {
          vpc_id     = "vpc-0123456789abcdef0"
          subnet_ids = ["subnet-0123456789abcdef0"]
        }
      }
    }
  }

  expect_failures = [var.services]
}

run "rejects_rule_with_both_sources" {
  command = plan

  variables {
    services = {
      api = {
        task = {
          containers = {
            app = { image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/api:1.4.0" }
          }
        }
        network = {
          vpc_id     = "vpc-0123456789abcdef0"
          subnet_ids = ["subnet-0123456789abcdef0"]
          ingress = [{
            port                         = 8080
            cidr_ipv4                    = "10.0.0.0/16"
            referenced_security_group_id = "sg-0fedcba9876543210"
          }]
        }
      }
    }
  }

  expect_failures = [var.services]
}

run "rejects_fargate_spot_when_disabled" {
  command = plan

  variables {
    capacity = {
      default_strategy = [{ provider = "FARGATE_SPOT", weight = 1 }]
    }
  }

  expect_failures = [var.capacity]
}

run "rejects_unknown_alarm_key" {
  command = plan

  variables {
    alarms = {
      disabled = ["api_disk_utilization"]
    }
  }

  expect_failures = [var.alarms]
}

run "rejects_lb_port_not_on_container" {
  command = plan

  variables {
    services = {
      api = {
        task = {
          containers = {
            app = {
              image = "111122223333.dkr.ecr.us-east-1.amazonaws.com/shop/api:1.4.0"
              ports = [8080]
            }
          }
        }
        network = {
          vpc_id     = "vpc-0123456789abcdef0"
          subnet_ids = ["subnet-0123456789abcdef0"]
        }
        load_balancers = [{
          target_group_arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:targetgroup/shop-api/0123456789abcdef"
          container_name   = "app"
          container_port   = 9090
        }]
      }
    }
  }

  expect_failures = [var.services]
}
