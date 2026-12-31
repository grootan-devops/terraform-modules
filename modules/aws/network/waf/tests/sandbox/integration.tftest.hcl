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
    block_page        = { body = "No", headers = { Retry-After = "60" } }
    body_limit_kb     = 32
    rate_limits       = { login = { limit = 100, window_seconds = 60, paths = ["/login"] } }

    rules = {
      admin = { priority = 1, conditions = [{ field = "path", compare = "starts_with", values = ["/admin"] }, { field = "ip", values = ["office"], not = true }] }
      bots  = { priority = 2, action = "count", labels = ["bot"], insert_headers = { visitor = "tool" }, conditions = [{ field = "header:user-agent", compare = "contains", values = ["curl", "wget"] }] }
      sql   = { priority = 3, conditions = [{ field = "query", compare = "sql_injection" }, { field = "asn", values = ["64500"], not = true }] }
      item  = { priority = 4, conditions = [{ field = "query:id", compare = "contains", values = ["../"] }] }
      tls   = { priority = 5, conditions = [{ field = "ja4", values = ["t13d1516h2_8daaf6152771_02713d6af862"] }] }
    }

    managed_rules = {
      common           = { except_paths = ["/health", "/status.json"] }
      known_bad_inputs = { paths = ["/api"] }
      ip_reputation    = {}
      bot_control      = { paths = ["/checkout"], bot_control = { level = "TARGETED", machine_learning = true } }
    }

    token_valid_seconds = { captcha = 60, challenge = 300 }

    hidden_data = {
      login   = { field = "header", keys = ["authorization", "x-api-key"] }
      session = { field = "cookie", keys = ["session"], hash = true }
      code    = { field = "query_argument", keys = ["code"] }
      body    = { field = "body" }
    }

    encryption = "aws_key"
    logs       = { create = true, actions = ["BLOCK"], labels = ["awswaf:managed:aws:core-rule-set:NoUserAgent_Header"], hide_path = true }
    alarms     = { create = true, thresholds = { blocked_requests = 100 } }
  }

  assert {
    condition     = strcontains(output.arn, ":regional/webacl/") && strcontains(output.own_rule_group_arn, "/rulegroup/") && output.log_group_name == "aws-waf-logs-waf-sbx-dev-test"
    error_message = "AWS must accept every rule and the log."
  }

  assert {
    condition     = length(aws_wafv2_web_acl.this.data_protection_config[0].data_protection) == 4 && length(aws_wafv2_web_acl_rule.managed) == 4
    error_message = "AWS must keep the hidden data, and accept the rule sets that look only at some paths."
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

run "block_by_default_with_a_group_of_another_web_acl" {
  state_key = "partner"

  variables {
    name           = "partner"
    default_action = "block"
    only_countries = ["DE"]
    block_page     = { body = "{}", content_type = "APPLICATION_JSON", headers = { Cache-Control = "no-store" }, for_default_action = true }
    rule_groups    = { first = { arn = run.remove_an_ip_set_in_use.own_rule_group_arn, priority = 500, actions = { blocked-countries = "count" } } }
  }

  assert {
    condition     = output.arn != run.remove_an_ip_set_in_use.arn && aws_wafv2_web_acl_rule.rule_group["first"].web_acl_arn == output.arn
    error_message = "AWS must accept the block page for the default action, and another action for one rule of the group."
  }
}
