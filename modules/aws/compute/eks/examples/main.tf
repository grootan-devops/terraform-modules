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
  name        = "cluster"

  key_user_arns   = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }
  grant_user_arns = { scaling = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling" }

  service_principals = {
    logs = {
      service            = "logs.eu-west-1.amazonaws.com"
      actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      encryption_context = { "aws:logs:arn" = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/eks/shop-prod-main/cluster" }
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-cluster" }
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cluster"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"
  nat         = { mode = "regional" }

  subnets = {
    public = {
      type        = "public"
      cidr_blocks = { "eu-west-1a" = "10.0.0.0/24", "eu-west-1b" = "10.0.1.0/24" }
    }
    private = {
      type        = "private"
      cidr_blocks = { "eu-west-1a" = "10.0.16.0/20", "eu-west-1b" = "10.0.32.0/20" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cluster"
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

module "uploads" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "uploads"
  kms_key_arn = module.kms.arn
}

module "files_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "files"
  vpc_id      = module.vpc.id
  ingress     = { nodes = { cidr_ipv4 = "10.0.0.0/16", from_port = 2049, to_port = 2049, description = "NFS from the nodes" } }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/efs?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "files"
  kms_key_arn        = module.kms.arn
  subnets            = module.vpc.subnet_ids_by_zone["private"]
  security_group_ids = [module.files_security_group.id]
}

module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "cluster"
  kms_key_arn = module.kms.arn

  plans = { daily = { resources = { tags = { Backup = "daily" } } } }
}

module "cluster" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  tags        = { Team = "platform" }

  kubernetes_version = "1.36"
  subnet_ids         = module.vpc.subnet_ids["private"]
  kms_key_arn        = module.kms.arn
  zonal_shift        = true
  control_plane      = { pack_nodes = true }

  api  = { from_cidrs = { vpn = "10.200.0.0/16" } }
  logs = { create = true, types = ["audit", "authenticator"], retention_in_days = 30 }

  access = {
    admins = {
      principal_arn = "arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/eu-west-1/AWSReservedSSO_PlatformAdmin_0123456789abcdef"
      permissions   = { cluster_admin = [] }
    }
    shop_team = {
      principal_arn = "arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/eu-west-1/AWSReservedSSO_ShopTeam_0123456789abcdef"
      permissions   = { edit = ["shop"], view = [] }
    }
    pipeline = {
      principal_arn = "arn:aws:iam::111122223333:role/shop-pipeline"
      permissions   = { cluster_admin = [] }
    }
  }

  node_groups = {
    main = {
      instance_types = ["t4g.medium"]
      min_size       = 2
      max_size       = 6
      newest_image   = true
    }
    batch = {
      instance_types = ["m7g.xlarge", "m8g.xlarge", "m6g.xlarge"]
      spot           = true
      min_size       = 0
      max_size       = 20
      labels         = { work = "batch" }
      taints         = [{ key = "work", value = "batch", effect = "NO_SCHEDULE" }]
      disk           = { size = 100, throughput = 250 }
    }
  }

  addons = {
    s3 = {
      buckets = { uploads = { arn = module.uploads.arn, prefix = "app/", write = true, kms_key_arn = module.kms.arn } }
    }
    efs            = { file_system_arns = [module.files.arn] }
    secrets_store  = {}
    metrics_server = {}
    coredns        = { configuration = jsonencode({ replicaCount = 3 }) }
  }

  apps = {
    checkout = {
      namespace       = "shop"
      service_account = "checkout"
      secret_arns     = ["arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-checkout-AbCdEf"]
      kms_key_arns    = [module.kms.arn]
    }
  }

  fargate_profiles = { reports = { selectors = [{ namespace = "reports" }] } }

  backup = { plan_id = module.backup.plan_ids["daily"], role_arn = module.backup.role_arn }
  alarms = { create = true, sns_topic_arn = module.alerts.arn, thresholds = { api_errors = 10 } }
  alerts = { cluster = { sns_topic_arn = module.alerts.arn } }
}

module "firewall_access" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = "shop"
  environment = "test"
  name        = "control-plane"
  vpc_id      = module.vpc.id
  ingress     = { tools = { cidr_ipv4 = "10.0.16.0/20", from_port = 443, to_port = 443, description = "Kubernetes API for the tools" } }
}

module "test_cluster" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks?ref=<version>"

  application = "shop"
  environment = "test"
  name        = "main"

  kubernetes_version       = "1.36"
  extended_support         = true
  subnet_ids               = module.vpc.subnet_ids["private"]
  security_group_ids       = [module.firewall_access.id]
  ip_family                = "ipv4"
  service_cidr             = "172.20.0.0/16"
  encryption               = "aws_key"
  deletion_protection      = false
  session_manager          = false
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-boundary"

  access = {
    admins = {
      principal_arn = "arn:aws:iam::111122223333:role/aws-reserved/sso.amazonaws.com/eu-west-1/AWSReservedSSO_PlatformAdmin_0123456789abcdef"
      permissions   = { cluster_admin = [] }
    }
  }

  oidc_provider = {
    name           = "company"
    issuer_url     = "https://login.example.com"
    client_id      = "kubernetes"
    username_claim = "email"
    groups_claim   = "groups"
  }

  node_role          = { managed_policy_arns = ["arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"] }
  cluster_autoscaler = { namespace = "autoscaler", service_account = "cluster-autoscaler" }

  node_groups = {
    main = {
      instance_types  = ["t4g.large"]
      cpu_credits     = "standard"
      update_count    = 1
      repair_settings = { parallel_count = 1, stop_above_percent = 50 }
    }
  }

  capabilities = {
    argocd = {
      identity_center_arn = "arn:aws:sso:::instance/ssoins-0123456789abcdef"
      admins              = { groups = ["a1b2c3d4-5678-90ab-cdef-111122223333"] }
    }
  }
}
