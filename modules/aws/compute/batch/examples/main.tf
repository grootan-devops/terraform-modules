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
  name        = "reports"

  key_user_arns   = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
  grant_user_arns = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }

  service_principals = {
    logs = {
      service            = "logs.eu-west-1.amazonaws.com"
      actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      encryption_context = { "aws:logs:arn" = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/batch/shop-prod-reports/jobs" }
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
    alerts = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-reports" }
    }
  }

  key_policy_statements = {
    failed-starts = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [{ test = "Bool", variable = "aws:PrincipalIsAWSService", values = ["true"] }]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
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

#trivy:ignore:AWS-0104
module "security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  vpc_id      = module.vpc.id

  egress = {
    https = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Images, logs and AWS APIs" }
    files = { cidr_ipv4 = "10.0.10.0/23", from_port = 2049, to_port = 2049, description = "EFS" }
  }
}

module "files_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports-files"
  vpc_id      = module.vpc.id
  ingress     = { jobs = { security_group_id = module.security_group.id, from_port = 2049, to_port = 2049 } }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  kms_key_arn = module.kms.arn

  subnets            = { "eu-west-1a" = module.vpc.subnet_ids["private"][0], "eu-west-1b" = module.vpc.subnet_ids["private"][1] }
  security_group_ids = [module.files_security_group.id]
  access_points      = { reports = {} }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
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

module "failed_starts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "failed-starts"
  kms_key_arn       = module.kms.arn
  dead_letter_queue = { create = false }
  producers         = { events = "arn:aws:events:eu-west-1:111122223333:rule/shop-prod-reports-batch-start-*" }
}

module "reports_bucket" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  kms_key_arn = module.kms.arn
}

module "jobs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/batch?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "reports"
  tags        = { Team = "reports" }
  kms_key_arn = module.kms.arn

  compute_environments = {
    main = {
      subnet_ids         = module.vpc.subnet_ids["private"]
      security_group_ids = [module.security_group.id]
      max_vcpus          = 32
    }
    cheap = {
      subnet_ids         = module.vpc.subnet_ids["private"]
      security_group_ids = [module.security_group.id]
      max_vcpus          = 64
      spot               = true
    }
    servers = {
      runs_on             = "ec2"
      subnet_ids          = module.vpc.subnet_ids["private"]
      security_group_ids  = [module.security_group.id]
      max_vcpus           = 128
      instance_types      = ["c7i", "m7i"]
      detailed_monitoring = true
      root_disk           = { size = 100, iops = 4000, throughput = 250 }
      update              = { wait_minutes = 120 }
    }
    cluster = {
      runs_on            = "eks"
      subnet_ids         = module.vpc.subnet_ids["private"]
      security_group_ids = ["sg-0123456789abcdef0"]
      instance_types     = ["m7i"]
    }
  }

  eks_cluster = {
    arn           = "arn:aws:eks:eu-west-1:111122223333:cluster/shop-prod-main"
    namespace     = "batch-jobs"
    node_role_arn = "arn:aws:iam::111122223333:role/shop-prod-main-eks-nodes-eu-west-1"
  }

  scheduling_policies = {
    teams = { weights = { finance = 0.5, "test*" = 4 }, reserve_percent = 10 }
  }

  job_queues = {
    reports = {
      compute_environments = ["cheap", "main"]
      priority             = 10
      cancel_stuck_after   = { too_big = 600, wrong_requirements = 600 }
    }
    heavy   = { compute_environments = ["servers"], scheduling_policy = "teams" }
    cluster = { compute_environments = ["cluster"] }
  }

  job_definitions = {
    daily = {
      image        = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/reports:1.4.0"
      command      = ["python", "report.py", "--day", "Ref::day"]
      parameters   = { day = "yesterday" }
      vcpus        = 2
      memory_mib   = 4096
      architecture = "x86_64"
      environment  = { LOG_LEVEL = "info" }
      secrets      = { DATABASE_LOGIN = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-reports-AbCdEf" }

      volumes = {
        scratch = { path = "/tmp" }
        files   = { path = "/files", efs = { file_system_arn = module.files.arn, access_point_arn = module.files.access_point_arns["reports"] } }
      }

      attempts    = 3
      retry_rules = [{ action = "exit", exit_code = "1" }]

      inline_policies = { write-reports = module.reports_bucket.writer_policy_json }
    }

    import = {
      image        = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/import:2.0.1"
      vcpus        = 0.75
      memory_mib   = 1536
      architecture = "arm64"
      sidecars = {
        proxy = { image = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/proxy:1.0.0", vcpus = 0.25, memory_mib = 512 }
      }
      parameters = { file = "none" }
      command    = ["import", "Ref::file"]
    }

    simulation = {
      image               = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/simulation:3.2.0"
      runs_on             = "ec2"
      nodes               = 4
      architecture        = "x86_64"
      vcpus               = 8
      memory_mib          = 30000
      timeout_seconds     = 21600
      scheduling_priority = 10
    }

    training = {
      image           = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/training:1.1.0"
      runs_on         = "eks"
      vcpus           = 4
      memory_mib      = 8192
      service_account = "training"
      user            = "1000:1000"
      run_as_non_root = true
      volumes         = { shared-memory = { path = "/dev/shm", size_gib = 2, in_memory = true } }
    }
  }

  schedules = {
    every-night = {
      expression     = "cron(0 2 * * ? *)"
      timezone       = "Europe/Dublin"
      job_queue      = "reports"
      job_definition = "daily"
      environment    = { LOG_LEVEL = "debug" }
    }
    simulation = {
      expression       = "rate(1 day)"
      job_queue        = "heavy"
      job_definition   = "simulation"
      share_identifier = "finance"
    }
  }

  events = {
    new-file = {
      pattern               = jsonencode({ source = ["aws.s3"], detail-type = ["Object Created"], detail = { bucket = { name = ["shop-prod-uploads"] } } })
      job_queue             = "reports"
      job_definition        = "import"
      parameters_from_event = { file = "$.detail.object.key" }
    }
  }

  execution_policy_arns    = ["arn:aws:iam::111122223333:policy/company-baseline"]
  secrets_kms_key_arns     = ["arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"]
  server_policy_arns       = ["arn:aws:iam::111122223333:policy/company-baseline"]
  session_manager          = false
  start_policy_arns        = ["arn:aws:iam::111122223333:policy/company-baseline"]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/company-boundary"

  execution_inline_policies = {
    fill-image-cache = jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Effect   = "Allow"
        Action   = ["ecr:BatchImportUpstreamImage"]
        Resource = ["arn:aws:ecr:eu-west-1:111122223333:repository/docker-hub/*"]
      }]
    })
  }

  dead_letter_queue = { arn = module.failed_starts.arn, kms_key_arn = module.kms.arn }
  logs              = { retention_in_days = 30 }

  alarms = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { reports_long_jobs = 3600000 } }
  alerts = { failed = { sns_topic_arn = module.alerts.arn, job_queues = ["reports", "heavy"] } }
}

module "jobs_with_own_roles" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/batch?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "reports"
  encryption  = "aws_key"

  execution_role = { arn = "arn:aws:iam::111122223333:role/shop-dev-start-containers" }
  server_role    = { arn = "arn:aws:iam::111122223333:role/shop-dev-ecs-servers" }

  compute_environments = {
    servers = {
      runs_on            = "ec2"
      subnet_ids         = module.vpc.subnet_ids["private"]
      security_group_ids = [module.security_group.id]
      max_vcpus          = 4
      instance_types     = ["default_arm64"]
    }
  }

  job_queues = { reports = { compute_environments = ["servers"] } }

  job_definitions = {
    daily = {
      image      = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop/reports:1.4.0"
      runs_on    = "ec2"
      vcpus      = 1
      memory_mib = 2048
      role       = { arn = "arn:aws:iam::111122223333:role/shop-dev-reports" }
    }
  }
}
