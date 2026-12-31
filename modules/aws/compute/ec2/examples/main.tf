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
  name        = "servers"

  key_user_arns   = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
  grant_user_arns = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-servers" }
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"
  nat         = { mode = "regional" }
  ipv6        = { enabled = true }

  subnets = {
    public = {
      type        = "public"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24" }
    }
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.10.0/24", "eu-west-1b" = "10.0.11.0/24" }

      ipv6_subnet_numbers = { "eu-west-1a" = 10, "eu-west-1b" = 11 }
    }
  }
}

module "load_balancer_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web-load-balancer"
  vpc_id      = module.vpc.id
  ingress     = { office = { cidr_ipv4 = "10.0.0.0/16", from_port = 443, to_port = 443 } }
  egress      = { web = { cidr_ipv4 = "10.0.10.0/23", from_port = 8080, to_port = 8080 } }
}

#trivy:ignore:AWS-0104
module "server_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"
  vpc_id      = module.vpc.id
  ingress     = { web = { security_group_id = module.load_balancer_security_group.id, from_port = 8080, to_port = 8080 } }
  egress      = { https = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Session Manager and updates" } }
}

module "load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"

  type               = "application"
  subnet_ids         = module.vpc.subnet_ids["private"]
  security_group_ids = [module.load_balancer_security_group.id]
  vpc_id             = module.vpc.id
  certificate_arn    = "arn:aws:acm:eu-west-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  target_groups = { web = { target_type = "instance", port = 8080, health_path = "/health" } }
  listeners     = { https = { port = 443, forward_to = "web" } }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"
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

module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "servers"
  kms_key_arn = module.kms.arn

  plans = { daily = { resources = { tags = { Backup = "daily" } } } }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web-files"
  kms_key_arn = module.kms.arn
}

module "signing_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "signing"
  trusted_services = ["ec2.amazonaws.com"]
}

module "web" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "web"
  tags        = { Team = "web" }

  instance_type      = "t4g.small"
  security_group_ids = [module.server_security_group.id]
  target_group_arns  = module.load_balancer.target_group_arns
  kms_key_arn        = module.kms.arn
  root_disk          = { size = 30, iops = 4000, throughput = 250 }
  data_disks         = { cache = { device_name = "/dev/sdf", size = 50 } }

  detailed_monitoring = true
  metadata            = { hop_limit = 2, tags = true }
  ipv6                = { addresses = 1, primary = true }
  connection_tracking = { tcp_established = 3600 }

  managed_policy_arns      = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"]
  inline_policies          = { files = module.files.writer_policy_json }
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/servers-boundary"

  user_data = <<-EOT
    #!/bin/bash
    dnf install -y nginx
    echo 'server { listen 8080; root /usr/share/nginx/html; location = /health { return 200; } }' > /etc/nginx/conf.d/web.conf
    systemctl enable --now nginx
  EOT

  group = {
    subnet_ids           = module.vpc.subnet_ids["private"]
    min_size             = 2
    max_size             = 10
    other_instance_types = ["t4g.medium", "m7g.large"]
    max_age_days         = 30
    on_abandoned_hook    = "retain"
  }

  spot = { percent = 50, on_demand_base = 2 }

  scaling = {
    cpu                   = 50
    forecast              = "watch"
    forecast_lead_seconds = 600
    metrics               = { memory = { target = 70, namespace = "CWAgent", name = "mem_used_percent" } }
    requests = {
      per_server        = 1000
      load_balancer_arn = module.load_balancer.arn
      target_group      = "web"
    }
    schedules = {
      morning = { cron = "0 7 * * 1-5", timezone = "Europe/Dublin", min_size = 4 }
      evening = { cron = "0 20 * * 1-5", timezone = "Europe/Dublin", min_size = 2 }
    }
  }

  rolling_update = {
    max_healthy = 150
    checkpoints = { percentages = [20, 100], wait_seconds = 600 }
  }

  lifecycle_hooks = {
    copy-logs = { on = "terminate", wait_seconds = 300, if_no_answer = "ABANDON" }
  }

  maintenance_times = {
    nights = { days = ["tuesday", "wednesday"], start_hour = 1, hours = 3 }
  }

  alarms = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { cpu = 85 } }
  alerts = { servers = { sns_topic_arn = module.alerts.arn } }
}

module "reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"

  instance_type      = "t4g.medium"
  cpu_credits        = "standard"
  security_group_ids = [module.server_security_group.id]
  kms_key_arn        = module.kms.arn
  data_disks         = { files = { device_name = "/dev/sdf", size = 100 } }
  backup             = { plan_id = module.backup.plan_ids["daily"], role_arn = module.backup.role_arn }
  maintenance_times  = { sunday = { days = ["sunday"], start_hour = 2, hours = 6 } }

  single = {
    subnet_id  = module.vpc.subnet_ids["public"][0]
    private_ip = "10.0.0.10"
    elastic_ip = {}

    schedule = {
      start    = "cron(0 7 ? * MON-FRI *)"
      stop     = "cron(0 19 ? * MON-FRI *)"
      timezone = "Europe/Dublin"
    }
  }

  alarms = { create = true, sns_topic_arn = module.alerts.arn, disabled = ["disk_check"] }
  alerts = { state = { sns_topic_arn = module.alerts.arn, events = ["terminated"] } }
}

module "simulation" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "simulation"

  instance_type        = "c8i.4xlarge"
  image                = { ssm_parameter_name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id" }
  cpu_options          = { cores = 8, threads_per_core = 1 }
  security_group_ids   = [module.server_security_group.id]
  encryption           = "aws_key"
  placement            = { strategy = "cluster" }
  capacity_reservation = { create = true, servers_per_subnet = 2 }
  warm_pool            = { min_size = 1, max_prepared = 4, reuse = true }

  group = {
    subnet_ids          = [module.vpc.subnet_ids["private"][0]]
    one_zone            = true
    min_size            = 2
    max_size            = 4
    bandwidth_weighting = "vpc-1"
    license_arns        = ["arn:aws:license-manager:eu-west-1:111122223333:license-configuration:lic-0123456789abcdef0123456789abcdef"]
  }
}

module "signing" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ec2?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "signing"

  instance_type      = "m7g.xlarge"
  nitro_enclaves     = true
  key_name           = "operations"
  session_manager    = false
  role               = { arn = module.signing_role.arn }
  security_group_ids = [module.server_security_group.id]
  kms_key_arn        = module.kms.arn

  single = {
    subnet_id       = module.vpc.subnet_ids["private"][1]
    stop_protection = true
  }
}
