data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "app"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    fargate = {
      service            = "fargate.amazonaws.com"
      actions            = ["kms:GenerateDataKeyWithoutPlaintext", "kms:CreateGrant"]
      encryption_context = { "aws:ecs:clusterAccount" = local.account_id, "aws:ecs:clusterName" = "${local.base_name}-app" }
      grant_operations   = ["Decrypt"]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/ecs/*${local.base_name}-app/*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:aws-waf-logs-*",
        ]
      }]
    }
  }
}

module "certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "app"
  domain_name = var.domain_name
  zone_id     = var.hosted_zone.id
}

module "access_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "access-logs"
  encryption    = "aws_key"
  log_delivery  = ["alb"]
  force_destroy = !var.protect
  retention     = { delete_after_days = var.log_retention_in_days }
}

#trivy:ignore:AWS-0053
module "load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application         = var.application
  environment         = var.environment
  name                = "app"
  type                = "application"
  public              = true
  vpc_id              = var.vpc_id
  subnet_ids          = var.public_subnet_ids
  security_group_ids  = [var.load_balancer_security_group_id]
  certificate_arn     = module.certificate.arn
  deletion_protection = var.protect
  logs                = { access = { bucket = module.access_logs.ready.name } }

  target_groups = { app = { port = var.app_port, health_path = var.health_path, draining_seconds = 30 } }

  listeners = {
    https = {
      port             = 443
      forward_to       = "app"
      response_headers = { strict_transport_security = "max-age=31536000", x_content_type_options = "nosniff", x_frame_options = "DENY" }
    }
  }

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"

  application      = var.application
  environment      = var.environment
  name             = "app"
  association_arns = { load_balancer = module.load_balancer.arn }
  rate_limits      = { all = { limit = 2000 } }
  upload_paths     = var.upload_paths
  kms_key_arn      = module.key.arn
  logs             = { create = true, retention_in_days = var.log_retention_in_days }
  alarms           = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "app" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecs?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "app"
  kms_key_arn = module.key.arn

  network = {
    subnet_ids         = var.app_subnet_ids
    security_group_ids = [var.app_security_group_id]
  }

  cluster = {
    container_insights    = var.container_insights
    log_retention_in_days = var.log_retention_in_days
  }

  services = {
    web = {
      image        = var.image
      architecture = var.architecture
      port         = var.app_port
      vcpus        = var.service.vcpus
      memory_mib   = var.service.memory_mib
      copies       = { min = var.service.min_copies, max = var.service.max_copies }
      capacity     = var.service.spot ? { fargate_spot = {} } : { fargate = {} }
      volumes      = { tmp = {} }
      mounts       = { tmp = { path = "/tmp" } }
      logs         = { retention_in_days = var.log_retention_in_days }

      stop_timeout_seconds = var.service.spot ? 120 : 30
      load_balancers       = { main = { target_group_arn = module.load_balancer.target_group_arns["app"] } }

      environment_variables = merge(var.environment_variables, {
        DATABASE_HOST  = var.database.endpoint
        DATABASE_NAME  = "app"
        DATABASE_PORT  = tostring(var.database.port)
        DATABASE_USER  = "app"
        UPLOADS_BUCKET = var.uploads_bucket.name
      })
      secrets              = { APP_SETTINGS = var.app_settings_secret_arn }
      secrets_kms_key_arns = [var.secrets_key_arn]

      inline_policies = {
        database = var.database.connect_policy_json
        uploads  = var.uploads_bucket.writer_policy_json
      }
    }
  }

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "address" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "app"
  type          = "public"
  domain_name   = var.hosted_zone.name
  existing_zone = { id = var.hosted_zone.id }

  records = {
    app = {
      description = "The app, behind the load balancer"
      name        = var.domain_name == var.hosted_zone.name ? "" : trimsuffix(var.domain_name, ".${var.hosted_zone.name}")
      type        = "A"
      alias       = { name = module.load_balancer.dns_name, zone_id = module.load_balancer.zone_id }
    }
  }
}
