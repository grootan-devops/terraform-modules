terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"

  service_principals = {
    fargate = {
      service            = "fargate.amazonaws.com"
      actions            = ["kms:GenerateDataKeyWithoutPlaintext", "kms:CreateGrant"]
      encryption_context = { "aws:ecs:clusterAccount" = "111122223333", "aws:ecs:clusterName" = "shop-prod-main" }
      grant_operations   = ["Decrypt"]
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
    alerts = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-ops" }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/ecs/shop-prod-main/*", "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/ecs/containerinsights/shop-prod-main/*"]
      }]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    public = {
      type        = "public"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24" }
    }
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }
    }
  }
}

#trivy:ignore:AWS-0104 #trivy:ignore:AWS-0107
module "balancer_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "balancer"
  vpc_id      = module.vpc.id
  ingress     = { https = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Users" } }
  egress      = { apps = { cidr_ipv4 = "10.0.10.0/23", from_port = 8080, to_port = 8080, description = "Web app" } }
}

#trivy:ignore:AWS-0104
module "apps_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "apps"
  vpc_id      = module.vpc.id

  ingress = {
    balancer = { security_group_id = module.balancer_security_group.id, from_port = 8080, to_port = 8080 }
    apps     = { self = true, from_port = 8080, to_port = 8080 }
  }

  egress = {
    https = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Images, logs and AWS APIs" }
    apps  = { self = true, from_port = 8080, to_port = 8080 }
    files = { security_group_id = module.files_security_group.id, from_port = 2049, to_port = 2049, description = "Pictures" }
  }
}

module "files_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  vpc_id      = module.vpc.id
  ingress     = { apps = { cidr_ipv4 = "10.0.10.0/23", from_port = 2049, to_port = 2049, description = "Apps" } }
}

module "pictures_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "pictures"
  kms_key_arn = module.kms.arn
}

module "pictures" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/files?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "pictures"
  bucket_arn         = module.pictures_bucket.ready.arn
  kms_key_arn        = module.kms.arn
  subnets            = module.vpc.subnet_ids_by_zone["private"]
  security_group_ids = [module.files_security_group.id]
  access_points      = { web = { path = "/web", uid = 1000, gid = 1000, permissions = "0750" } }
}

#trivy:ignore:AWS-0053
module "load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "web"
  type               = "application"
  public             = true
  subnet_ids         = module.vpc.subnet_ids["public"]
  security_group_ids = [module.balancer_security_group.id]
  vpc_id             = module.vpc.id
  certificate_arn    = "arn:aws:acm:eu-west-1:111122223333:certificate/0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f"

  target_groups = {
    web_a = { port = 8080, health_path = "/health" }
    web_b = { port = 8080, health_path = "/health" }
  }

  listeners = {
    https = {
      port     = 443
      response = { status = 404, body = "Not found" }

      rules = {
        web = {
          priority        = 20
          hosts           = ["shop.example.com"]
          forward_weights = { web_a = 100, web_b = 0 }
          ecs_release     = true
        }
        test = {
          priority    = 10
          hosts       = ["test.shop.example.com"]
          forward_to  = "web_b"
          ecs_release = true
        }
      }
    }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
}

module "ops" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "ops"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "ecs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  tags        = { Team = "shop" }
  kms_key_arn = module.kms.arn

  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  managed_server_roles     = { server_policy_arns = ["arn:aws:iam::111122223333:policy/server-inventory"] }

  network = {
    subnet_ids         = module.vpc.subnet_ids["private"]
    security_group_ids = [module.apps_security_group.id]
  }

  cluster = {
    default_capacity      = { fargate = {} }
    container_insights    = "basic"
    shell_logs            = true
    log_retention_in_days = 30
    namespace             = { arn = "arn:aws:servicediscovery:eu-west-1:111122223333:namespace/ns-0123456789abcdef" }
  }

  managed_servers = {
    general = {
      subnet_ids         = module.vpc.subnet_ids["private"]
      security_group_ids = [module.apps_security_group.id]
      idle_seconds       = 600
    }
  }

  own_servers = {
    special = {
      auto_scaling_group_arn = "arn:aws:autoscaling:eu-west-1:111122223333:autoScalingGroup:0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f:autoScalingGroupName/shop-prod-servers"
      target_percent         = 90
    }
  }

  daemons = {
    metrics = {
      image                 = "public.ecr.aws/cloudwatch-agent/cloudwatch-agent:latest"
      read_only             = false
      temp_folders          = { "/tmp" = 64 }
      drop_capabilities     = ["NET_RAW"]
      limits                = { nofile = { soft = 4096, hard = 8192 } }
      stop_timeout_seconds  = 30
      restart               = { after_seconds = 120 }
      host_folders          = { proc = { host_path = "/proc", path = "/rootfs/proc" } }
      managed_policy_arns   = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"]
      environment_variables = { CW_CONFIG_CONTENT = jsonencode({ metrics = { metrics_collected = { statsd = {} } } }) }
    }
  }

  services = {
    web = {
      image                 = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/web:1.4.0"
      port                  = 8080
      vcpus                 = 0.5
      memory_mib            = 1024
      environment_variables = { LOG_LEVEL = "info", CATALOG_URL = "http://catalog:8080" }
      secrets               = { DATABASE_LOGIN = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-web-AbCdEf" }
      health_check          = { command = ["CMD-SHELL", "curl -f http://localhost:8080/health || exit 1"] }
      mounts                = { tmp = { path = "/tmp" }, pictures = { path = "/pictures" } }
      service_connect       = {}

      volumes = {
        tmp      = {}
        pictures = { s3_files = { file_system_arn = module.pictures.arn, access_point_arn = module.pictures.access_point_arns["web"] } }
      }

      load_balancers = {
        main = {
          target_group_arn = module.load_balancer.target_group_arns["web_a"]
          release = {
            other_target_group_arn = module.load_balancer.target_group_arns["web_b"]
            listener_rule_arn      = module.load_balancer.listener_rule_arns["https/web"]
            test_listener_rule_arn = module.load_balancer.listener_rule_arns["https/test"]
          }
        }
      }

      release = {
        type             = "canary"
        canary_percent   = 10
        wait_minutes     = 15
        keep_old_minutes = 30
        alarm_names      = ["shop-prod-web-load-balancer-target_errors"]
        hooks = {
          check   = { stages = ["after_test_traffic"], lambda_arn = "arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-release-check:live" }
          approve = { stages = ["before_traffic"], pause = { timeout_minutes = 120 } }
        }
      }

      copies = { min = 2, max = 20 }
      scaling = {
        cpu                   = 60
        memory                = 75
        forecast              = "on"
        forecast_lead_seconds = 600
        schedules             = { opening = { expression = "cron(0 7 * * ? *)", timezone = "Europe/Dublin", min = 4, max = 20 }, closing = { expression = "cron(0 22 * * ? *)", timezone = "Europe/Dublin", min = 2, max = 20 }, sale = { expression = "cron(0 6 * * ? *)", timezone = "Europe/Dublin", start_time = "2027-11-20T00:00:00Z", end_time = "2027-12-01T00:00:00Z", min = 10, max = 20 } }
      }
    }

    worker = {
      image                = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/worker:2.0.1"
      stop_timeout_seconds = 120
      capacity             = { fargate_spot = {} }
      inline_policies      = { read-orders = module.orders.consumer_policy_json }

      copies = { min = 0, max = 10 }
      scaling = {
        queue     = { name = "shop-prod-orders", messages_per_copy = 50 }
        schedules = { night = { expression = "cron(0 1 * * ? *)", min = 0, max = 30 }, morning = { expression = "cron(0 6 * * ? *)", min = 0, max = 10 } }
      }
    }

    catalog = {
      image        = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/catalog:3.1.0"
      port         = 8080
      ports        = { "8080" = { app_protocol = "http" } }
      vcpus        = 2
      memory_mib   = 4096
      capacity     = { general = {} }
      read_only    = false
      shell_access = true
      volumes      = { index = { ebs = { size_gib = 50 } } }
      mounts       = { index = { path = "/index" } }

      sidecars = {
        prepare = {
          image     = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/catalog-index:3.1.0"
          essential = false
          mounts    = { index = { path = "/index" } }
        }
      }
      depends_on = { prepare = "succeeded" }

      service_connect = { endpoints = { catalog = { request_timeout_seconds = 30 } } }
      release         = { managed_by = "pipeline" }
      deployer = {
        principal_arns  = { github = "arn:aws:iam::111122223333:role/github-catalog" }
        repository_arns = { catalog = "arn:aws:ecr:eu-west-1:111122223333:repository/shop/catalog" }
      }

      logs = { retention_in_days = 14 }
    }

    reports = {
      image     = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/reports:1.2.0"
      capacity  = { special = {} }
      placement = { pack_by = "memory", only_on = ["attribute:ecs.instance-type =~ m7g.*"] }
      copies    = { min = 2, max = 6 }
      scaling   = { cpu = 70, only_add = false, paused = false }
    }
  }

  alarms = { create = true, sns_topic_arn = module.ops.arn, thresholds = { web_running_copies = 2 } }
  alerts = {
    problems = { sns_topic_arn = module.ops.arn }
    releases = { sns_topic_arn = module.ops.arn, services = ["web"], events = ["release_waiting", "release_done"] }
  }
}

module "partner_apps" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecs?ref=<version>"

  application      = "loyalty"
  environment      = "prod"
  name             = "main"
  encryption       = "aws_key"
  existing_cluster = { arn = module.ecs.arn }
  cluster_details  = module.ecs.cluster_details

  network = {
    subnet_ids         = module.vpc.subnet_ids["private"]
    security_group_ids = [module.apps_security_group.id]
  }

  services = {
    points = {
      image    = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/loyalty/points:1.0.0"
      port     = 8080
      capacity = { general = {} }
    }
  }
}
