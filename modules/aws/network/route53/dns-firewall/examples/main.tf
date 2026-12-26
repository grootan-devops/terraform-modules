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
  region = "us-east-1"
}

provider "aws" {
  alias  = "workload"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  managed_domain_lists = {
    aggregate = "rslvr-fdl-0123456789abcdef1"
    malware   = "rslvr-fdl-0123456789abcdef2"
    botnet    = "rslvr-fdl-0123456789abcdef3"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-alerts"

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = ["111122223333"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:platform-prod-dns-alerts" }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:platform-prod-dns-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "hub"
  cidr_block  = "10.0.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.0.0.0/24", "us-east-1b" = "10.0.1.0/24" }
    }
  }
}

module "dns_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"
  tags        = { Team = "network" }

  rule_groups = {
    baseline = {
      rules = {
        company = {
          priority          = 100
          action            = "ALLOW"
          domains           = ["corp.example.com", "*.corp.example.com"]
          trust_redirection = true
        }
        malware = {
          priority       = 200
          action         = "BLOCK"
          domain_list_id = local.managed_domain_lists.malware
          block_response = "NXDOMAIN"
        }
        botnet = {
          priority       = 210
          action         = "BLOCK"
          domain_list_id = local.managed_domain_lists.botnet
        }
        aggregate = {
          priority       = 220
          action         = "ALERT"
          domain_list_id = local.managed_domain_lists.aggregate
        }
        sinkhole = {
          priority       = 300
          action         = "BLOCK"
          domains        = ["old.example.com"]
          block_response = "OVERRIDE"
          block_override = { domain = "blocked.example.com", ttl = 60 }
        }
        mail = {
          priority   = 310
          action     = "BLOCK"
          domains    = ["mail.example.com"]
          query_type = "MX"
        }
        tunneling = { priority = 400, action = "ALERT", threat = "DNS_TUNNELING", confidence = "HIGH" }
        dga       = { priority = 410, action = "ALERT", threat = "DGA", confidence = "MEDIUM" }
        words     = { priority = 420, action = "BLOCK", threat = "DICTIONARY_DGA", confidence = "HIGH" }
      }
    }

    allowlist = {
      rules = {
        aws  = { priority = 100, action = "ALLOW", domains = ["*.amazonaws.com"] }
        rest = { priority = 200, action = "BLOCK", domains = ["*"] }
      }
    }

    resolved-ip = {}
  }

  associations = {
    hub-baseline = {
      vpc_id              = module.vpc.id
      rule_group          = "baseline"
      priority            = 200
      mutation_protection = true
    }
    hub-central = {
      vpc_id        = module.vpc.id
      rule_group_id = "rslvr-frg-0123456789abcdef0"
      priority      = 101
    }
    hub-resolved-ip = {
      vpc_id     = module.vpc.id
      rule_group = "resolved-ip"
      priority   = 900
    }
    restricted = {
      vpc_id     = "vpc-0123456789abcdef1"
      rule_group = "allowlist"
      priority   = 101
    }
  }

  fail_mode = {
    hub        = { vpc_id = module.vpc.id, mode = "open" }
    restricted = { vpc_id = "vpc-0123456789abcdef1", mode = "closed" }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["allowlist_queries"]
    thresholds = {
      baseline_queries         = 10000
      allowlist_queries        = 10000
      baseline_malware_matches = 1
      baseline_botnet_matches  = 1
      allowlist_rest_matches   = 100
      hub-baseline_vpc_queries = 5000
    }
  }

  alerts = {
    blocked = {
      sns_topic_arn = module.alerts.arn
      actions       = ["BLOCK"]
    }
    every-match = {
      sns_topic_arn = module.alerts.arn
      enabled       = false
    }
  }
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "dns"

  shares = {
    dns-firewall = {
      resource_arns = [module.dns_firewall.rule_group_arns["baseline"]]
      share_with    = ["444455556666"]
    }
  }
}

module "workload_vpc" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "app"
  cidr_block  = "10.1.0.0/16"
  encryption  = "aws_key"

  subnets = {
    private = {
      type        = "private"
      cidr_blocks = { "us-east-1a" = "10.1.0.0/24", "us-east-1b" = "10.1.1.0/24" }
    }
  }
}

module "workload_dns_firewall" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "dns"

  associations = {
    app = {
      vpc_id        = module.workload_vpc.id
      rule_group_id = module.dns_firewall.rule_group_ids["baseline"]
      priority      = 101
    }
  }

  fail_mode = {
    app = { vpc_id = module.workload_vpc.id }
  }

  depends_on = [module.ram]
}
