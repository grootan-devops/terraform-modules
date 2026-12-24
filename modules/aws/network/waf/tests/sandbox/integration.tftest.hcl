provider "aws" {}

variables {
  application = "waf-sbx"
  environment = "dev"
  name        = "test"
}

run "own_and_managed_rules" {
  variables {
    allowed_ips       = ["203.0.113.0/24", "2001:db8::/32"]
    blocked_countries = ["KP"]
    ip_sets           = { office = ["192.0.2.0/24"] }
    block_page        = { body = "No" }
    rate_limits       = { login = { limit = 100, window_seconds = 60, paths = ["/login"] } }

    rules = {
      admin = { priority = 1, conditions = [{ field = "path", compare = "starts_with", values = ["/admin"] }, { field = "ip", values = ["office"], not = true }] }
      bots  = { priority = 2, action = "count", labels = ["bot"], conditions = [{ field = "header:user-agent", compare = "contains", values = ["curl", "wget"] }] }
      sql   = { priority = 3, conditions = [{ field = "query", compare = "sql_injection" }, { field = "asn", values = ["64500"], not = true }] }
    }

    encryption = "aws_key"
    logs       = { create = true, actions = ["BLOCK"] }
    alarms     = { create = true, thresholds = { blocked_requests = 100 } }
  }

  assert {
    condition     = strcontains(output.arn, ":regional/webacl/") && strcontains(output.own_rule_group_arn, "/rulegroup/") && output.log_group_name == "aws-waf-logs-waf-sbx-dev-test"
    error_message = "AWS must accept every rule and the log."
  }
}

run "remove_an_ip_set_in_use" {
  variables {
    blocked_countries = ["KP"]
    encryption        = "aws_key"
  }

  assert {
    condition     = length(aws_wafv2_ip_set.this) == 0 && length(aws_wafv2_rule_group.own) == 1
    error_message = "A list must go after the rule that used it."
  }
}
