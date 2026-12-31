variables {
  application = "shop"
  environment = "dev"
  name        = "dns"
}

mock_provider "aws" {
  mock_resource "aws_route53_resolver_firewall_domain_list" {
    defaults = {
      id  = "rslvr-fdl-mock"
      arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-domain-list/rslvr-fdl-mock"
    }
  }

  mock_resource "aws_route53_resolver_firewall_rule_group" {
    defaults = {
      id  = "rslvr-frg-mock"
      arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-mock"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = length(aws_route53_resolver_firewall_domain_list.this) + length(aws_route53_resolver_firewall_rule_group.this) + length(aws_route53_resolver_firewall_rule.this) + length(aws_route53_resolver_firewall_rule_group_association.this) + length(aws_route53_resolver_firewall_config.this) + length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0
    error_message = "Nothing may be created by default."
  }

  assert {
    condition     = length(output.rule_group_ids) + length(output.rule_group_arns) + length(output.alarm_arns) + length(output.alert_rule_arns) == 0
    error_message = "Every output must be empty by default."
  }
}

run "every_rule" {
  command = apply

  variables {
    tags = { Team = "network", Name = "ignored" }

    rule_groups = {
      baseline = {
        rules = {
          company   = { priority = 100, action = "ALLOW", domains = ["Corp.Example.COM", "*.corp.example.com."], trust_redirection = true }
          malware   = { priority = 200, action = "BLOCK", domain_list_id = "rslvr-fdl-0123456789abcdef0", block_response = "NXDOMAIN" }
          sinkhole  = { priority = 300, action = "BLOCK", domains = ["old.example.com"], block_response = "OVERRIDE", block_override = { domain = "blocked.example.com", ttl = 60 } }
          mail      = { priority = 310, action = "BLOCK", domains = ["mail.example.com"], query_type = "MX" }
          all       = { priority = 320, action = "ALERT", domains = ["*"] }
          tunneling = { priority = 400, action = "ALERT", threat = "DNS_TUNNELING", confidence = "HIGH" }
          dga       = { priority = 410, action = "BLOCK", threat = "DGA", confidence = "LOW" }
        }
      }
      resolved = {}
    }
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule_group.this["baseline"].name == "shop-dev-dns-baseline" && aws_route53_resolver_firewall_rule_group.this["resolved"].name == "shop-dev-dns-resolved"
    error_message = "Each rule group is named <application>-<environment>-<name>-<key>, also without rules."
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule_group.this["baseline"].tags["Name"] == "shop-dev-dns-baseline" && aws_route53_resolver_firewall_rule_group.this["baseline"].tags["Team"] == "network" && aws_route53_resolver_firewall_rule_group.this["baseline"].tags["ManagedBy"] == "Terraform"
    error_message = "The governance tags win over the tags of the caller."
  }

  assert {
    condition     = join(",", sort(keys(aws_route53_resolver_firewall_domain_list.this))) == "baseline/all,baseline/company,baseline/mail,baseline/sinkhole"
    error_message = "A domain list exists only for a rule with domains."
  }

  assert {
    condition     = join(",", sort(aws_route53_resolver_firewall_domain_list.this["baseline/company"].domains)) == "*.corp.example.com.,corp.example.com." && join(",", aws_route53_resolver_firewall_domain_list.this["baseline/all"].domains) == "*."
    error_message = "Domains are sent in lower case with one trailing dot."
  }

  assert {
    condition     = aws_route53_resolver_firewall_domain_list.this["baseline/company"].name == "shop-dev-dns-baseline-company" && aws_route53_resolver_firewall_domain_list.this["baseline/company"].tags["Name"] == "shop-dev-dns-baseline-company"
    error_message = "A domain list has the name of its group and rule."
  }

  assert {
    condition     = length(aws_route53_resolver_firewall_rule.this) == 7 && alltrue([for rule in aws_route53_resolver_firewall_rule.this : rule.firewall_rule_group_id == "rslvr-frg-mock"]) && aws_route53_resolver_firewall_rule.this["baseline/company"].name == "shop-dev-dns-baseline-company"
    error_message = "Every rule is in its rule group."
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule.this["baseline/company"].action == "ALLOW" && aws_route53_resolver_firewall_rule.this["baseline/company"].priority == 100 && aws_route53_resolver_firewall_rule.this["baseline/company"].firewall_domain_list_id == "rslvr-fdl-mock" && aws_route53_resolver_firewall_rule.this["baseline/company"].firewall_domain_redirection_action == "TRUST_REDIRECTION_DOMAIN" && aws_route53_resolver_firewall_rule.this["baseline/company"].block_response == null
    error_message = "An ALLOW rule with its own list takes its priority and redirection, and no block response."
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule.this["baseline/malware"].firewall_domain_list_id == "rslvr-fdl-0123456789abcdef0" && aws_route53_resolver_firewall_rule.this["baseline/malware"].block_response == "NXDOMAIN" && aws_route53_resolver_firewall_rule.this["baseline/malware"].firewall_domain_redirection_action == "INSPECT_REDIRECTION_DOMAIN"
    error_message = "A rule with domain_list_id uses that list, and inspects redirections by default."
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule.this["baseline/sinkhole"].block_response == "OVERRIDE" && aws_route53_resolver_firewall_rule.this["baseline/sinkhole"].block_override_dns_type == "CNAME" && aws_route53_resolver_firewall_rule.this["baseline/sinkhole"].block_override_domain == "blocked.example.com" && aws_route53_resolver_firewall_rule.this["baseline/sinkhole"].block_override_ttl == 60
    error_message = "block_override reaches the rule as a CNAME."
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule.this["baseline/mail"].q_type == "MX" && aws_route53_resolver_firewall_rule.this["baseline/mail"].block_response == "NODATA"
    error_message = "query_type reaches the rule, and BLOCK answers NODATA by default."
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule.this["baseline/tunneling"].dns_threat_protection == "DNS_TUNNELING" && aws_route53_resolver_firewall_rule.this["baseline/tunneling"].confidence_threshold == "HIGH" && aws_route53_resolver_firewall_rule.this["baseline/tunneling"].action == "ALERT" && aws_route53_resolver_firewall_rule.this["baseline/dga"].block_response == "NODATA"
    error_message = "A threat rule takes the threat and confidence."
  }

  assert {
    condition     = output.rule_group_ids["baseline"] == "rslvr-frg-mock" && can(regex(":firewall-rule-group/", output.rule_group_arns["resolved"]))
    error_message = "The IDs and ARNs of the rule groups are outputs."
  }
}

run "associations_and_fail_mode" {
  command = apply

  variables {
    rule_groups = { baseline = {} }

    associations = {
      own    = { vpc_id = "vpc-0123456789abcdef0", rule_group = "baseline", priority = 200, mutation_protection = false }
      shared = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "rslvr-frg-0123456789abcdef0", priority = 101 }
    }

    fail_mode = {
      app   = { vpc_id = "vpc-0123456789abcdef0", mode = "open" }
      other = { vpc_id = "vpc-0123456789abcdef1" }
    }
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule_group_association.this["own"].firewall_rule_group_id == "rslvr-frg-mock" && aws_route53_resolver_firewall_rule_group_association.this["shared"].firewall_rule_group_id == "rslvr-frg-0123456789abcdef0"
    error_message = "An association uses a group of this call or one that exists."
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule_group_association.this["own"].name == "shop-dev-dns-own" && aws_route53_resolver_firewall_rule_group_association.this["own"].vpc_id == "vpc-0123456789abcdef0" && aws_route53_resolver_firewall_rule_group_association.this["own"].priority == 200 && aws_route53_resolver_firewall_rule_group_association.this["own"].tags["Name"] == "shop-dev-dns-own"
    error_message = "An association takes its name, VPC, priority and tags."
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule_group_association.this["own"].mutation_protection == "DISABLED" && aws_route53_resolver_firewall_rule_group_association.this["shared"].mutation_protection == "ENABLED"
    error_message = "mutation_protection is on by default and always sent."
  }

  assert {
    condition     = aws_route53_resolver_firewall_config.this["app"].firewall_fail_open == "ENABLED" && aws_route53_resolver_firewall_config.this["other"].firewall_fail_open == "DISABLED" && aws_route53_resolver_firewall_config.this["other"].resource_id == "vpc-0123456789abcdef1"
    error_message = "open lets queries through, closed is the default."
  }
}

run "association_only" {
  command = apply

  variables {
    associations = { app = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "rslvr-frg-0123456789abcdef0", priority = 101 } }
    alerts       = { blocked = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:dns" } }
    alarms       = { create = true, thresholds = { app_vpc_queries = 10 } }
  }

  assert {
    condition     = length(aws_route53_resolver_firewall_rule_group.this) == 0 && length(aws_route53_resolver_firewall_rule_group_association.this) == 1 && length(output.rule_group_ids) == 0
    error_message = "A call with only an association creates no rule group."
  }

  assert {
    condition     = join(",", jsondecode(aws_cloudwatch_event_rule.alert["blocked"].event_pattern).detail["firewall-rule-group-id"]) == "rslvr-frg-0123456789abcdef0"
    error_message = "The alert covers the shared rule group."
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "app_vpc_queries" && local.alarms["app_vpc_queries"].dimensions.FirewallRuleGroupId == "rslvr-frg-0123456789abcdef0" && local.alarms["app_vpc_queries"].dimensions.VpcId == "vpc-0123456789abcdef0"
    error_message = "The VPC alarm names the shared rule group and the VPC."
  }
}

run "alarms" {
  command = apply

  variables {
    rule_groups = {
      baseline = {
        rules = {
          company   = { priority = 100, action = "ALERT", domains = ["example.com"] }
          malware   = { priority = 200, action = "BLOCK", domain_list_id = "rslvr-fdl-0123456789abcdef0" }
          tunneling = { priority = 400, action = "ALERT", threat = "DNS_TUNNELING", confidence = "HIGH" }
        }
      }
      quiet = {}
    }

    associations = { app = { vpc_id = "vpc-0123456789abcdef0", rule_group = "baseline", priority = 101 } }

    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:dns"
      disabled      = ["baseline_company_matches"]
      thresholds    = { baseline_queries = 100, baseline_company_matches = 7, baseline_malware_matches = 1, app_vpc_queries = 50 }
    }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "app_vpc_queries,baseline_malware_matches,baseline_queries"
    error_message = "An alarm exists only with a threshold, and disabled wins."
  }

  assert {
    condition     = local.alarms["baseline_queries"].metric_name == "FirewallRuleGroupQueryVolume" && local.alarms["baseline_queries"].namespace == "AWS/Route53Resolver" && local.alarms["baseline_queries"].dimensions.FirewallRuleGroupId == "rslvr-frg-mock" && local.alarms["baseline_queries"].threshold == 100
    error_message = "The group alarm counts the queries of its rule group."
  }

  assert {
    condition     = local.alarms["baseline_malware_matches"].metric_name == "FirewallRuleQueryVolume" && local.alarms["baseline_malware_matches"].dimensions.FirewallDomainListId == "rslvr-fdl-0123456789abcdef0" && local.alarms["baseline_malware_matches"].threshold == 1
    error_message = "The rule alarm counts the queries of its domain list."
  }

  assert {
    condition     = local.alarms["app_vpc_queries"].metric_name == "FirewallRuleGroupVpcQueryVolume" && local.alarms["app_vpc_queries"].dimensions.VpcId == "vpc-0123456789abcdef0"
    error_message = "The VPC alarm counts the queries of one VPC."
  }
}

run "alarms_off_with_thresholds" {
  command = plan

  variables {
    rule_groups = { baseline = {} }
    alarms      = { thresholds = { baseline_queries = 1 } }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "Alarms are off until create is true."
  }
}

run "alerts" {
  command = apply

  variables {
    rule_groups  = { baseline = {} }
    associations = { shared = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "rslvr-frg-0123456789abcdef0", priority = 101 } }

    alerts = {
      blocked = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:dns", actions = ["BLOCK"] }
      every   = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:dns", enabled = false }
    }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["blocked"].event_pattern).source[0] == "aws.route53resolver" && join(",", jsondecode(aws_cloudwatch_event_rule.alert["blocked"].event_pattern)["detail-type"]) == "DNS Firewall Block"
    error_message = "An alert with BLOCK matches only block events."
  }

  assert {
    condition     = join(",", jsondecode(aws_cloudwatch_event_rule.alert["every"].event_pattern)["detail-type"]) == "DNS Firewall Alert,DNS Firewall Block" && aws_cloudwatch_event_rule.alert["every"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["blocked"].state == "ENABLED"
    error_message = "Both actions are the default, and enabled = false pauses."
  }

  assert {
    condition     = join(",", jsondecode(aws_cloudwatch_event_rule.alert["blocked"].event_pattern).detail["firewall-rule-group-id"]) == "rslvr-frg-mock,rslvr-frg-0123456789abcdef0"
    error_message = "An alert names only the rule groups of this call."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["blocked"].name == "shop-dev-dns-dns-firewall-blocked" && aws_cloudwatch_event_target.alert["blocked"].arn == "arn:aws:sns:eu-west-1:111122223333:dns" && can(regex(":rule/", output.alert_rule_arns["blocked"]))
    error_message = "Each alert has a rule, a target and an output."
  }
}

run "features_on" {
  command   = apply
  state_key = "on_off"

  variables {
    rule_groups  = { baseline = { rules = { bad = { priority = 100, action = "BLOCK", domains = ["example.com"] } } } }
    associations = { app = { vpc_id = "vpc-0123456789abcdef0", rule_group = "baseline", priority = 101 } }
    fail_mode    = { app = { vpc_id = "vpc-0123456789abcdef0", mode = "open" } }
    alarms       = { create = true, thresholds = { baseline_queries = 1 } }
    alerts       = { blocked = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:dns" } }
  }

  assert {
    condition     = length(aws_route53_resolver_firewall_rule.this) == 1 && length(output.alarm_arns) == 1 && length(output.alert_rule_arns) == 1
    error_message = "Every feature is on."
  }
}

run "features_off" {
  command   = apply
  state_key = "on_off"

  variables {
    rule_groups = { baseline = {} }
  }

  assert {
    condition     = length(aws_route53_resolver_firewall_rule_group.this) == 1 && length(aws_route53_resolver_firewall_rule.this) + length(aws_route53_resolver_firewall_domain_list.this) + length(aws_route53_resolver_firewall_rule_group_association.this) + length(aws_route53_resolver_firewall_config.this) + length(output.alarm_arns) + length(output.alert_rule_arns) == 0
    error_message = "The extra resources go and the rule group stays."
  }
}

run "null_inputs" {
  command = apply

  variables {
    tags = null

    rule_groups = {
      baseline = {
        rules = {
          bad = {
            priority          = 100
            action            = "BLOCK"
            domains           = ["example.com"]
            domain_list_id    = null
            threat            = null
            confidence        = null
            query_type        = null
            trust_redirection = null
            block_response    = null
            block_override    = null
          }
        }
      }
      empty = { rules = null }
    }

    associations = { app = { vpc_id = "vpc-0123456789abcdef0", rule_group = "baseline", rule_group_id = null, priority = 101, mutation_protection = null } }
    fail_mode    = { app = { vpc_id = "vpc-0123456789abcdef0", mode = null } }
    alarms       = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts       = { blocked = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:dns", actions = null, enabled = null } }
  }

  assert {
    condition     = aws_route53_resolver_firewall_rule.this["baseline/bad"].block_response == "NODATA" && aws_route53_resolver_firewall_rule.this["baseline/bad"].firewall_domain_redirection_action == "INSPECT_REDIRECTION_DOMAIN" && aws_route53_resolver_firewall_rule_group_association.this["app"].mutation_protection == "ENABLED" && aws_route53_resolver_firewall_config.this["app"].firewall_fail_open == "DISABLED" && aws_cloudwatch_event_rule.alert["blocked"].state == "ENABLED" && length(output.alarm_arns) == 0
    error_message = "null behaves as if the input was not set."
  }
}

run "null_maps" {
  command = plan

  variables {
    rule_groups  = null
    associations = null
    fail_mode    = null
    alarms       = null
    alerts       = null
  }

  assert {
    condition     = length(aws_route53_resolver_firewall_rule_group.this) + length(aws_route53_resolver_firewall_rule_group_association.this) == 0
    error_message = "null maps create nothing."
  }
}

run "limits" {
  command = apply

  variables {
    rule_groups = {
      "g${replace(format("%50s", ""), " ", "x")}" = {}

      g = {
        rules = {
          "r${replace(format("%48s", ""), " ", "x")}" = { priority = 1, action = "ALERT", domains = ["${replace(format("%251s", ""), " ", "a")}.com"] }
          low                                         = { priority = 2, action = "BLOCK", domains = ["example.com"], block_response = "OVERRIDE", block_override = { domain = "example.com", ttl = 1 } }
          high                                        = { priority = 3, action = "BLOCK", domains = ["example.net"], block_response = "OVERRIDE", block_override = { domain = "example.com", ttl = 604800 }, query_type = "TYPE65534" }
        }
      }
    }

    associations = {
      first                                       = { vpc_id = "vpc-0123456789abcdef0", rule_group = "g", priority = 100 }
      "l${replace(format("%50s", ""), " ", "x")}" = { vpc_id = "vpc-0123456789abcdef1", rule_group = "g", priority = 9900 }
    }
  }

  assert {
    condition     = length(aws_route53_resolver_firewall_rule.this) == 3 && length(aws_route53_resolver_firewall_rule_group.this) == 2 && length(aws_route53_resolver_firewall_rule_group_association.this) == 2
    error_message = "The limits are accepted."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_dot" {
  command = plan

  variables {
    application = "my.shop"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(47) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    tags = { "bad*key" = "value" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    tags = { "aws:team" = "value" }
  }

  expect_failures = [var.tags]
}

run "group_key_bad" {
  command = plan

  variables {
    rule_groups = { "Base_Line" = {} }
  }

  expect_failures = [var.rule_groups]
}

run "group_key_too_long" {
  command = plan

  variables {
    rule_groups = { "g${replace(format("%51s", ""), " ", "x")}" = {} }
  }

  expect_failures = [var.rule_groups]
}

run "group_null" {
  command = plan

  variables {
    rule_groups = { baseline = null }
  }

  expect_failures = [var.rule_groups]
}

run "rule_null" {
  command = plan

  variables {
    rule_groups = { baseline = { rules = { bad = null } } }
  }

  expect_failures = [var.rule_groups]
}

run "rule_key_bad" {
  command = plan

  variables {
    rule_groups = { baseline = { rules = { "a_b" = { priority = 1, action = "ALERT", domains = ["example.com"] } } } }
  }

  expect_failures = [var.rule_groups]
}

run "action_unknown" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "DROP", domains = ["example.com"] } } } }
  }

  expect_failures = [var.rule_groups]
}

run "priority_zero" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 0, action = "ALERT", domains = ["example.com"] } } } }
  }

  expect_failures = [var.rule_groups]
}

run "priority_twice" {
  command = plan

  variables {
    rule_groups = { g = { rules = {
      a = { priority = 1, action = "ALERT", domains = ["example.com"] }
      b = { priority = 1, action = "ALERT", domains = ["example.net"] }
    } } }
  }

  expect_failures = [var.rule_groups]
}

run "no_source" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "two_sources" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", domains = ["example.com"], domain_list_id = "rslvr-fdl-0123456789abcdef0" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "domains_empty" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", domains = [] } } } }
  }

  expect_failures = [var.rule_groups]
}

run "domain_bad" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", domains = ["https://example.com"] } } } }
  }

  expect_failures = [var.rule_groups]
}

run "domain_too_long" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", domains = ["${replace(format("%252s", ""), " ", "a")}.com"] } } } }
  }

  expect_failures = [var.rule_groups]
}

run "domain_list_id_bad" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", domain_list_id = "AWSManagedDomainsMalwareDomainList" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "domain_list_twice" {
  command = plan

  variables {
    rule_groups = { g = { rules = {
      a = { priority = 1, action = "ALERT", domain_list_id = "rslvr-fdl-0123456789abcdef0" }
      b = { priority = 2, action = "BLOCK", domain_list_id = "rslvr-fdl-0123456789abcdef0" }
    } } }
  }

  expect_failures = [var.rule_groups]
}

run "threat_unknown" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", threat = "PHISHING", confidence = "HIGH" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "confidence_missing" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", threat = "DGA" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "confidence_without_threat" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", domains = ["example.com"], confidence = "HIGH" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "threat_allow" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALLOW", threat = "DGA", confidence = "HIGH" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "query_type_unknown" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", domains = ["example.com"], query_type = "ANY" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "query_type_number_too_high" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", domains = ["example.com"], query_type = "TYPE65535" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "query_type_with_threat" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", threat = "DGA", confidence = "HIGH", query_type = "A" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "trust_redirection_with_threat" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", threat = "DGA", confidence = "HIGH", trust_redirection = true } } } }
  }

  expect_failures = [var.rule_groups]
}

run "block_response_without_block" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", domains = ["example.com"], block_response = "NODATA" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "block_response_unknown" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "BLOCK", domains = ["example.com"], block_response = "REFUSED" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "override_missing" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "BLOCK", domains = ["example.com"], block_response = "OVERRIDE" } } } }
  }

  expect_failures = [var.rule_groups]
}

run "override_without_response" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "BLOCK", domains = ["example.com"], block_override = { domain = "example.net", ttl = 60 } } } } }
  }

  expect_failures = [var.rule_groups]
}

run "override_ttl_zero" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "BLOCK", domains = ["example.com"], block_response = "OVERRIDE", block_override = { domain = "example.net", ttl = 0 } } } } }
  }

  expect_failures = [var.rule_groups]
}

run "association_key_bad" {
  command = plan

  variables {
    associations = { "a_b" = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "rslvr-frg-0123456789abcdef0", priority = 101 } }
  }

  expect_failures = [var.associations]
}

run "association_null" {
  command = plan

  variables {
    associations = { app = null }
  }

  expect_failures = [var.associations]
}

run "association_vpc_bad" {
  command = plan

  variables {
    associations = { app = { vpc_id = "my-vpc", rule_group_id = "rslvr-frg-0123456789abcdef0", priority = 101 } }
  }

  expect_failures = [var.associations]
}

run "association_priority_low" {
  command = plan

  variables {
    associations = { app = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "rslvr-frg-0123456789abcdef0", priority = 99 } }
  }

  expect_failures = [var.associations]
}

run "association_priority_high" {
  command = plan

  variables {
    associations = { app = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "rslvr-frg-0123456789abcdef0", priority = 9901 } }
  }

  expect_failures = [var.associations]
}

run "association_no_group" {
  command = plan

  variables {
    associations = { app = { vpc_id = "vpc-0123456789abcdef0", priority = 101 } }
  }

  expect_failures = [var.associations]
}

run "association_unknown_group" {
  command = plan

  variables {
    associations = { app = { vpc_id = "vpc-0123456789abcdef0", rule_group = "missing", priority = 101 } }
  }

  expect_failures = [var.associations]
}

run "association_group_arn" {
  command = plan

  variables {
    associations = { app = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef0", priority = 101 } }
  }

  expect_failures = [var.associations]
}

run "association_priority_twice" {
  command = plan

  variables {
    associations = {
      a = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "rslvr-frg-0123456789abcdef0", priority = 101 }
      b = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "rslvr-frg-0123456789abcdef1", priority = 101 }
    }
  }

  expect_failures = [var.associations]
}

run "association_group_twice" {
  command = plan

  variables {
    associations = {
      a = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "rslvr-frg-0123456789abcdef0", priority = 101 }
      b = { vpc_id = "vpc-0123456789abcdef0", rule_group_id = "rslvr-frg-0123456789abcdef0", priority = 102 }
    }
  }

  expect_failures = [var.associations]
}

run "fail_mode_key_bad" {
  command = plan

  variables {
    fail_mode = { "A" = { vpc_id = "vpc-0123456789abcdef0" } }
  }

  expect_failures = [var.fail_mode]
}

run "fail_mode_null" {
  command = plan

  variables {
    fail_mode = { app = null }
  }

  expect_failures = [var.fail_mode]
}

run "fail_mode_vpc_bad" {
  command = plan

  variables {
    fail_mode = { app = { vpc_id = "my-vpc" } }
  }

  expect_failures = [var.fail_mode]
}

run "fail_mode_unknown" {
  command = plan

  variables {
    fail_mode = { app = { vpc_id = "vpc-0123456789abcdef0", mode = "ENABLED" } }
  }

  expect_failures = [var.fail_mode]
}

run "fail_mode_vpc_twice" {
  command = plan

  variables {
    fail_mode = {
      a = { vpc_id = "vpc-0123456789abcdef0" }
      b = { vpc_id = "vpc-0123456789abcdef0", mode = "open" }
    }
  }

  expect_failures = [var.fail_mode]
}

run "alarms_topic_bad" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "my-topic" }
  }

  expect_failures = [var.alarms]
}

run "alarms_disabled_unknown" {
  command = plan

  variables {
    alarms = { disabled = ["missing_queries"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_for_threat_rule" {
  command = plan

  variables {
    rule_groups = { g = { rules = { r = { priority = 1, action = "ALERT", threat = "DGA", confidence = "HIGH" } } } }
    alarms      = { create = true, thresholds = { g_r_matches = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_zero" {
  command = plan

  variables {
    rule_groups = { g = {} }
    alarms      = { thresholds = { g_queries = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alerts_key_bad" {
  command = plan

  variables {
    rule_groups = { g = {} }
    alerts      = { "A" = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:dns" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_fifo_topic" {
  command = plan

  variables {
    rule_groups = { g = {} }
    alerts      = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:dns.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_allow" {
  command = plan

  variables {
    rule_groups = { g = {} }
    alerts      = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:dns", actions = ["ALLOW"] } }
  }

  expect_failures = [var.alerts]
}

run "alerts_without_group" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:dns" } }
  }

  expect_failures = [var.alerts]
}
