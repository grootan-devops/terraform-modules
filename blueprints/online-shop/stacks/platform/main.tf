data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  dns_suffix = data.aws_partition.current.dns_suffix
  base_name  = "${var.application}-${var.environment}"
  warehouse  = var.connect_warehouse ? var.warehouse : null

  cluster_name = "${local.base_name}-main"
  private_name = "app.${var.internal_zone.name}"
  scaling_role = "arn:${local.partition}:iam::${local.account_id}:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"
  logs         = { create = true, retention_in_days = var.log_retention_in_days }
  alarms       = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  log_actions  = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]

  # CloudFront lives in us-east-1 for the whole account. With the Region in the name two Regions of one environment do not meet there.
  edge_name = "edge-${local.region}"
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "platform"
  deletion_window_in_days = var.protect ? 30 : 7
  key_user_arns           = { scaling = local.scaling_role }
  grant_user_arns         = { scaling = local.scaling_role }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${local.dns_suffix}"] }
      actions    = local.log_actions
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/eks/${local.base_name}-*",
          "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/containerinsights/${local.base_name}-*",
        ]
      }]
    }
  }
}

module "edge_key" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application             = var.application
  environment             = var.environment
  name                    = local.edge_name
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.us-east-1.${local.dns_suffix}"] }
      actions    = local.log_actions
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:${local.partition}:logs:us-east-1:${local.account_id}:log-group:/aws/vendedlogs/cloudfront/${local.base_name}-*",
          "arn:${local.partition}:logs:us-east-1:${local.account_id}:log-group:aws-waf-logs-*",
        ]
      }]
    }
  }
}

module "edge_alarms" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"
  providers = { aws = aws.us_east_1 }
  count     = var.alarms ? 1 : 0

  application   = var.application
  environment   = var.environment
  name          = "${local.edge_name}-alarms"
  kms_key_arn   = module.edge_key.arn
  publishers    = { alarms = "arn:${local.partition}:cloudwatch:us-east-1:${local.account_id}:alarm:*" }
  subscriptions = var.alarm_email == null ? {} : { mail = { protocol = "email", endpoint = var.alarm_email } }
}

module "site_certificate" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application = var.application
  environment = var.environment
  name        = "site"
  domain_name = var.domain_name
  zone_id     = var.hosted_zone.id
}

module "private_certificate" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/acm?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "app"
  domain_name = "app.internal.${var.domain_name}"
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

module "load_balancer" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/load-balancer?ref=<version>"

  application         = var.application
  environment         = var.environment
  name                = "app"
  type                = "application"
  vpc_id              = var.vpc_id
  subnet_ids          = var.subnet_ids["app"]
  security_group_ids  = [var.security_group_ids["load_balancer"]]
  certificate_arn     = module.private_certificate.arn
  redirect_http       = false
  zonal_shift         = true
  deletion_protection = var.protect
  logs                = { access = { bucket = module.access_logs.ready.name } }

  # The pods enter themselves here, with a TargetGroupBinding in Kubernetes.
  target_groups = { shop = { port = var.app_port, health_path = var.health_path, draining_seconds = 30 } }

  listeners = {
    https = {
      port       = 443
      forward_to = "shop"
      rules = merge(
        local.warehouse == null ? {} : {
          warehouse = { priority = 10, paths = ["/warehouse*"], source_cidr_blocks = [local.warehouse.cidr_block], forward_to = "shop" }
        },
        {
          only-warehouse = { priority = 20, paths = ["/warehouse*"], response = { status = 403, content_type = "text/plain", body = "Only for the warehouse." } }
        },
      )
    }
  }

  alarms = local.alarms
}

module "private_address" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "app-internal"
  type          = "private"
  domain_name   = var.internal_zone.name
  existing_zone = { id = var.internal_zone.id }

  records = {
    app = {
      description = "The shop for the warehouse and the team, without the internet"
      name        = "app"
      type        = "A"
      alias       = { name = module.load_balancer.dns_name, zone_id = module.load_balancer.zone_id }
    }
  }
}

module "firewall" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/waf?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application  = var.application
  environment  = var.environment
  name         = local.edge_name
  scope        = "cloudfront"
  rate_limits  = { all = { limit = 2000 } }
  upload_paths = var.upload_paths
  kms_key_arn  = module.edge_key.arn
  logs         = local.logs
  alarms       = { create = var.alarms, sns_topic_arn = one(module.edge_alarms[*].arn) }
}

module "pictures" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "pictures"
  encryption    = "aws_key"
  force_destroy = !var.protect

  policy_statements = {
    CloudFront = {
      actions           = ["s3:GetObject"]
      resource_suffixes = ["/*"]
      principals        = [{ type = "Service", identifiers = ["cloudfront.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceArn", values = [module.site.arn] }]
    }
  }
}

module "site" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"
  providers = { aws = aws.us_east_1 }

  application     = var.application
  environment     = var.environment
  name            = local.edge_name
  domain_names    = [var.domain_name]
  certificate_arn = module.site_certificate.arn
  web_acl_arn     = module.firewall.arn
  edge_locations  = var.edge_locations

  origins = {
    shop     = { type = "private", domain_name = local.private_name, arn = module.load_balancer.arn }
    pictures = { type = "s3", domain_name = module.pictures.bucket_regional_domain_name }
  }
  default_behavior = { origin = "shop" }
  behaviors        = [{ path = "/pictures/*", origin = "pictures" }]

  logs        = local.logs
  kms_key_arn = module.edge_key.arn
  alarms      = { create = var.alarms, sns_topic_arn = one(module.edge_alarms[*].arn) }
}

module "address" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/zone?ref=<version>"
  providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "site"
  type          = "public"
  domain_name   = var.hosted_zone.name
  existing_zone = { id = var.hosted_zone.id }

  records = {
    for type in ["A", "AAAA"] : lower(type) => {
      description = "The shop, behind CloudFront"
      name        = var.domain_name == var.hosted_zone.name ? "" : trimsuffix(var.domain_name, ".${var.hosted_zone.name}")
      type        = type
      alias       = { name = module.site.domain_name, zone_id = module.site.hosted_zone_id }
    }
  }
}

module "switches" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/appconfig?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "switches"
  description = "Switches that the team turns while the shop runs."
  kms_key_arn = module.key.arn

  environments = {
    shop = {
      description         = "The shop. Too many errors after a change turn the old switches on again."
      rollback_alarm_arns = var.alarms ? [module.load_balancer.alarm_arns["target_errors"]] : []
    }
  }

  profiles = {
    features = {
      type = "feature_flags"
      hosted = {
        content = jsonencode({
          version = "1"
          flags   = { for name, text in var.switches : name => { name = text } }
          values  = { for name in keys(var.switches) : name => { enabled = false } }
        })
        changed_by_hand = true
      }
      deploy_to = { shop = {} }
    }
  }
}

module "settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/parameter-store?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "settings"

  # Everything that the pods must know about AWS. They read it when they start, so the files for Kubernetes have no address in them.
  parameters = {
    for name, value in {
      assistant-arn         = var.assistant.arn
      best-sellers-table    = var.tables["best-sellers"].name
      cache-host            = var.cache.host
      cache-port            = tostring(var.cache.port)
      cache-user            = var.cache.user
      clicks-stream         = var.clicks.name
      customers-client-id   = var.customers.client_id
      customers-issuer      = var.customers.issuer_url
      customers-sign-in     = var.customers.sign_in_domain
      database-host         = var.database.host
      database-name         = "shop"
      database-port         = tostring(var.database.port)
      database-user         = "shop"
      event-bus             = var.events.arn
      invoices-bucket       = var.invoices_bucket.name
      labels-url            = "http://labels.${var.internal_zone.name}:${var.label_port}"
      live-http-host        = var.live.http_host
      live-realtime-host    = var.live.realtime_host
      order-rights-store    = var.order_rights.id
      products-table        = var.tables["products"].name
      returns-queue         = var.returns.queue_url
      returns-workflow      = var.returns.arn
      search-collection     = var.search.collection_name
      search-endpoint       = var.search.endpoint
      search-model          = var.search.embedding_model
      search-vectors-bucket = var.search.vectors_bucket
      app-secret            = var.secret_arns["app"]
      site-url              = "https://${var.domain_name}"
      stock-table           = var.tables["stock"].name
      switches-application  = module.switches.id
      switches-environment  = module.switches.environment_ids["shop"]
      switches-profile      = module.switches.profile_ids["features"]
    } : name => { value = value }
  }
}

module "container_logs" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/log-group?ref=<version>"
  for_each = toset(["application", "dataplane", "host", "performance"])

  application       = var.application
  environment       = var.environment
  name              = "containers-${each.key}"
  log_group_name    = "/aws/containerinsights/${local.cluster_name}/${each.key}"
  kms_key_arn       = module.key.arn
  retention_in_days = var.log_retention_in_days

  # Nobody reads a mail address or card number in the log, also when the code writes one by mistake.
  data_protection = {
    create = each.key == "application"
    data_identifiers = each.key != "application" ? [] : [
      for name in ["CreditCardNumber", "EmailAddress"] : "arn:${local.partition}:dataprotection::aws:data-identifier/${name}"
    ]
  }
}

module "cluster" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks?ref=<version>"

  application         = var.application
  environment         = var.environment
  name                = "main"
  kubernetes_version  = var.kubernetes_version
  subnet_ids          = var.subnet_ids["app"]
  kms_key_arn         = module.key.arn
  zonal_shift         = true
  deletion_protection = var.protect
  api                 = { from_security_groups = { team = var.security_group_ids["team"] } }
  logs                = { create = true, types = ["audit", "authenticator"], retention_in_days = var.log_retention_in_days }

  access = merge(
    { for label, arn in var.cluster_admin_arns : label => { principal_arn = arn, permissions = { cluster_admin = [] } } },
    { for label, arn in var.shop_team_arns : label => { principal_arn = arn, permissions = { edit = ["shop"], view = [] } } },
  )

  node_groups = {
    main = {
      instance_types     = var.nodes.instance_types
      spot               = var.spot
      min_size           = var.nodes.min
      max_size           = var.nodes.max
      security_group_ids = [var.security_group_ids["app"]]
    }
  }

  addons = {
    cloudwatch     = {}
    efs            = { file_system_arns = [var.labels.arn] }
    metrics_server = {}
  }

  apps = {
    shop = {
      namespace       = "shop"
      service_account = "shop"
      secret_arns     = [var.secret_arns["app"]]
      kms_key_arns    = [var.secrets_key_arn]
      inline_policies = {
        assistant    = var.assistant.invoke_policy_json
        best-sellers = var.tables["best-sellers"].reader_policy_json
        cache        = var.cache.connect_policy_json
        clicks       = var.clicks.producer_policy_json
        database     = var.database.connect_policy_json
        events       = var.events.publisher_policy_json
        invoices     = var.invoices_bucket.reader_policy_json
        live         = var.live.publish_policy_json
        order-rights = var.order_rights.ask_policy_json
        products     = var.tables["products"].reader_policy_json
        returns      = var.returns.start_policy_json
        parcels      = var.returns.consumer_policy_json
        settings     = module.settings.reader_policy_json
        stock        = var.tables["stock"].reader_policy_json
        switches     = module.switches.reader_policy_json["shop"]
        # AWS checks the token of the return, so there is no ARN to name.
        parcel-is-here = jsonencode({
          Version   = "2012-10-17"
          Statement = [{ Effect = "Allow", Action = ["states:SendTaskSuccess", "states:SendTaskFailure"], Resource = ["*"] }]
        })
      }
    }

    search = { namespace = "shop", service_account = "search", role = { arn = var.search.role_arn } }

    # Enters the pods into our target group, and may change nothing else.
    load-balancer-controller = {
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
      inline_policies = {
        targets = jsonencode({
          Version = "2012-10-17"
          Statement = [
            {
              Effect   = "Allow"
              Action   = ["elasticloadbalancing:RegisterTargets", "elasticloadbalancing:DeregisterTargets"]
              Resource = [module.load_balancer.target_group_arns["shop"]]
            },
            {
              Effect = "Allow"
              Action = [
                "ec2:DescribeAvailabilityZones", "ec2:DescribeInstances", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups",
                "ec2:DescribeSubnets", "ec2:DescribeVpcs", "elasticloadbalancing:DescribeTargetGroups", "elasticloadbalancing:DescribeTargetHealth",
              ]
              Resource = ["*"]
            },
          ]
        })
      }
    }
  }

  alarms = local.alarms
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

# With one server there is no other zone to go to, and the weekly practice would take the shop down.
module "leave_broken_zone" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/arc?ref=<version>"
  count  = var.alarms && var.nodes.min > 1 ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "zones"

  zonal_autoshift = {
    for label, arn in { load-balancer = module.load_balancer.arn, cluster = module.cluster.arn } : label => {
      resource_arn                    = arn
      outcome_alarm_arns              = [module.load_balancer.alarm_arns["target_errors"]]
      allowed_windows                 = var.zone_test_windows
    }
  }

  alerts = { shifts = { sns_topic_arn = var.alarm_topic_arn } }
}
