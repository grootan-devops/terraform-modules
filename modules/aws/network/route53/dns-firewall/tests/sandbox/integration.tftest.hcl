variable "sandbox_zone" {
  type = string
}

variable "sandbox_managed_domain_list_id" {
  type = string
}

provider "aws" {}

variables {
  application = "dnsfw-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../vpc"
  }

  variables {
    cidr_block = "10.90.0.0/24"
    encryption = "aws_key"
    subnets    = { data = { type = "isolated", cidr_blocks = { (var.sandbox_zone) = "10.90.0.0/28" } } }
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    service_principals = {
      alarms = {
        service         = "cloudwatch.amazonaws.com"
        actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
        source_accounts = [split(":", run.setup_vpc.arn)[4]]
      }

      events = {
        service            = "events.amazonaws.com"
        actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
        encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:${split(":", run.setup_vpc.arn)[3]}:${split(":", run.setup_vpc.arn)[4]}:dnsfw-sbx-dev-test" }
      }
    }
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../../integration/sns"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
    publishers  = { alarms = "arn:aws:cloudwatch:${split(":", run.setup_vpc.arn)[3]}:${split(":", run.setup_vpc.arn)[4]}:alarm:*" }

    policy_statements = {
      EventBridge = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.setup_vpc.arn)[4]] }]
      }
    }
  }
}

run "every_feature" {
  variables {
    rule_groups = {
      lists = {
        rules = {
          company  = { priority = 100, action = "ALLOW", domains = ["corp.example.com", "*.corp.example.com"], trust_redirection = true }
          managed  = { priority = 200, action = "BLOCK", domain_list_id = var.sandbox_managed_domain_list_id, block_response = "NXDOMAIN" }
          sinkhole = { priority = 300, action = "BLOCK", domains = ["old.example.com"], block_response = "OVERRIDE", block_override = { domain = "blocked.example.com", ttl = 60 } }
          mail     = { priority = 310, action = "BLOCK", domains = ["mail.example.com"], query_type = "MX" }
          rest     = { priority = 900, action = "ALERT", domains = ["*"] }
        }
      }

      threats = {
        rules = {
          tunneling = { priority = 100, action = "ALERT", threat = "DNS_TUNNELING", confidence = "HIGH" }
          dga       = { priority = 200, action = "BLOCK", threat = "DGA", confidence = "MEDIUM" }
          words     = { priority = 300, action = "ALERT", threat = "DICTIONARY_DGA", confidence = "LOW" }
        }
      }
    }

    associations = {
      lists   = { vpc_id = run.setup_vpc.id, rule_group = "lists", priority = 101 }
      threats = { vpc_id = run.setup_vpc.id, rule_group = "threats", priority = 200 }
    }

    fail_mode = { test = { vpc_id = run.setup_vpc.id, mode = "open" } }

    alarms = {
      create        = true
      sns_topic_arn = run.setup_topic.arn
      thresholds    = { lists_queries = 1000, lists_managed_matches = 1, lists_vpc_queries = 1000 }
    }

    alerts = { matches = { sns_topic_arn = run.setup_topic.arn } }
  }

  assert {
    condition     = can(regex("^rslvr-frg-", output.rule_group_ids["lists"])) && can(regex("^rslvr-frg-", output.rule_group_ids["threats"]))
    error_message = "AWS must accept both rule groups and every rule."
  }

  assert {
    condition     = join(",", sort(aws_route53_resolver_firewall_domain_list.this["lists/company"].domains)) == "*.corp.example.com.,corp.example.com." && join(",", aws_route53_resolver_firewall_domain_list.this["lists/rest"].domains) == "*."
    error_message = "AWS must return the domains as the module sends them."
  }

  assert {
    condition     = length(output.alarm_arns) == 3 && can(regex(":rule/dnsfw-sbx-dev-test-matches$", output.alert_rule_arns["matches"]))
    error_message = "AWS must accept the alarms and the EventBridge rule."
  }
}

run "block_to_alert" {
  variables {
    rule_groups = {
      lists = {
        rules = {
          mail = { priority = 310, action = "ALERT", domains = ["mail.example.com"], query_type = "MX" }
        }
      }
    }

    associations = { lists = { vpc_id = run.setup_vpc.id, rule_group = "lists", priority = 101 } }
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule.this["lists/mail"].action == "ALERT"
    error_message = "AWS must change a BLOCK rule to ALERT."
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule.this["lists/mail"].block_response == null || aws_route53_resolver_firewall_rule.this["lists/mail"].block_response == ""
    error_message = "AWS must drop the block response of a rule that is no longer BLOCK, or every plan shows a change."
  }
}
