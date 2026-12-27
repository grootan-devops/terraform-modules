variables {
  application = "shop"
  environment = "dev"
  name        = "web"
}

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_resource "aws_wafv2_web_acl" {
    defaults = { arn = "arn:aws:wafv2:eu-west-1:111122223333:regional/webacl/mocked/0123" }
  }

  mock_resource "aws_wafv2_ip_set" {
    defaults = { arn = "arn:aws:wafv2:eu-west-1:111122223333:regional/ipset/mocked/0123" }
  }

  mock_resource "aws_wafv2_rule_group" {
    defaults = { arn = "arn:aws:wafv2:eu-west-1:111122223333:regional/rulegroup/mocked/0123" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:aws-waf-logs-mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = aws_wafv2_web_acl.this.scope == "REGIONAL" && length(aws_wafv2_web_acl.this.default_action[0].allow) == 1 && { for key, rule in aws_wafv2_web_acl_rule.managed : key => rule.priority } == { common = 240, ip_reputation = 210, known_bad_inputs = 230 }
    error_message = "Three free rule sets of AWS must protect the app."
  }

  assert {
    condition     = length(aws_wafv2_web_acl_rule.managed["common"].override_action[0].none) == 1 && aws_wafv2_web_acl_rule.managed["common"].statement[0].managed_rule_group_statement[0].name == "AWSManagedRulesCommonRuleSet"
    error_message = "The rule sets must block, not only count."
  }

  assert {
    condition     = length(aws_wafv2_rule_group.own) + length(aws_wafv2_ip_set.this) + length(aws_wafv2_web_acl_association.this) + length(aws_wafv2_web_acl_logging_configuration.this) + length(aws_wafv2_api_key.this) + length(output.alarm_arns) == 0 && output.own_rule_group_arn == null && output.log_group_name == null
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.arn == "arn:aws:wafv2:eu-west-1:111122223333:regional/webacl/mocked/0123" && aws_wafv2_web_acl.this.tags["Name"] == "shop-dev-web"
    error_message = "Outputs and tags must be set."
  }
}

run "every_feature" {
  command   = apply
  state_key = "all"

  variables {
    association_arns    = { web = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/web/0123456789abcdef" }
    allowed_ips         = ["203.0.113.0/24", "2001:db8::/32"]
    blocked_ips         = ["198.51.100.7/32"]
    blocked_countries   = ["KP"]
    client_ip_header    = "X-Forwarded-For"
    ip_sets             = { office = ["192.0.2.0/24"] }
    block_page          = { body = "<h1>No</h1>", status = 429 }
    body_limit_kb       = 32
    token_domains       = ["example.com"]
    captcha_key_domains = ["example.com"]
    rate_limits = {
      all   = { limit = 1000 }
      login = { limit = 50, window_seconds = 60, paths = ["/login", "/Reset"], action = "captcha" }
    }
    rules = {
      admin = { priority = 1, conditions = [{ field = "path", compare = "starts_with", values = ["/Admin"] }, { field = "ip", values = ["office"], not = true }] }
      bots  = { priority = 2, action = "count", labels = ["bot"], conditions = [{ field = "header:User-Agent", compare = "contains", values = ["curl", "wget"] }] }
      sql   = { priority = 3, action = "challenge", conditions = [{ field = "query", compare = "sql_injection" }] }
      xss   = { priority = 4, conditions = [{ field = "cookies", compare = "cross_site_scripting" }] }
      many  = { priority = 5, action = "allow", conditions = [{ field = "body", compare = "larger_than", values = ["1000"] }, { field = "country", values = ["DE"] }, { field = "asn", values = ["64500"] }, { field = "path", compare = "regex", values = ["^/A"], case_sensitive = true }, { field = "label", values = ["bot"] }] }
    }
    rule_groups = { team = { arn = "arn:aws:wafv2:eu-west-1:111122223333:regional/rulegroup/team/0123", priority = 600, count_only = true } }
    managed_rules = {
      common           = { actions = { SizeRestrictions_BODY = "count", NoUserAgent_HEADER = "captcha" }, version = "Version_1.0" }
      php              = { count_only = true }
      bot_control      = { bot_control = { level = "TARGETED" } }
      anti_ddos        = { anti_ddos = { challenge = false } }
      account_takeover = { login = { path = "/login" } }
      account_creation = { login = { path = "/new", registration_page = "/signup" } }
    }
    logs       = { create = true, retention_in_days = 7, actions = ["BLOCK", "COUNT"], hide_query = true }
    encryption = "aws_key"
    alarms     = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts", thresholds = { blocked_requests = 100, allowed_requests = 100000 }, disabled = ["allowed_requests"] }
  }

  assert {
    condition     = [for rule in jsondecode(aws_wafv2_rule_group.own[0].rules_json) : rule.Name] == ["allowed-ipv4", "allowed-ipv6", "blocked-ipv4", "blocked-countries", "rate-all", "rate-login", "admin", "bots", "sql", "xss", "many"] && [for rule in jsondecode(aws_wafv2_rule_group.own[0].rules_json) : rule.Priority] == [for index in range(11) : index]
    error_message = "Your own rules must be in order: allowed addresses first."
  }

  assert {
    condition     = jsondecode(aws_wafv2_rule_group.own[0].rules_json)[5].Statement.RateBasedStatement.Limit == 50 && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[5].Statement.RateBasedStatement.EvaluationWindowSec == 60 && length(jsondecode(aws_wafv2_rule_group.own[0].rules_json)[5].Statement.RateBasedStatement.ScopeDownStatement.OrStatement.Statements) == 2 && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[5].Statement.RateBasedStatement.AggregateKeyType == "FORWARDED_IP" && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[5].Action == { Captcha = {} }
    error_message = "A rate limit must follow its paths and window."
  }

  assert {
    condition     = jsondecode(aws_wafv2_rule_group.own[0].rules_json)[6].Statement.AndStatement.Statements[0].ByteMatchStatement.SearchString == "/admin" && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[6].Statement.AndStatement.Statements[1].NotStatement.Statement.IPSetReferenceStatement.IPSetForwardedIPConfig.HeaderName == "X-Forwarded-For" && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[6].Action.Block.CustomResponse.ResponseCode == 429
    error_message = "All conditions must match, and not must turn one around."
  }

  assert {
    condition     = jsondecode(aws_wafv2_rule_group.own[0].rules_json)[7].RuleLabels[0].Name == "bot" && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[7].Statement.OrStatement.Statements[0].ByteMatchStatement.FieldToMatch.SingleHeader.Name == "user-agent" && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[8].Statement.SqliMatchStatement.SensitivityLevel == "LOW" && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[9].Statement.XssMatchStatement.FieldToMatch.Cookies.MatchScope == "VALUE"
    error_message = "Headers, labels and attacks must be found."
  }

  assert {
    condition     = [for statement in jsondecode(aws_wafv2_rule_group.own[0].rules_json)[10].Statement.AndStatement.Statements : one(keys(statement))] == ["SizeConstraintStatement", "GeoMatchStatement", "AsnMatchStatement", "RegexMatchStatement", "LabelMatchStatement"] && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[10].Statement.AndStatement.Statements[3].RegexMatchStatement.TextTransformations[0].Type == "NONE" && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[10].Statement.AndStatement.Statements[2].AsnMatchStatement.AsnList == [64500]
    error_message = "Every kind of condition must work."
  }

  assert {
    condition     = length(aws_wafv2_web_acl_rule.managed["php"].override_action[0].count) == 1 && length(aws_wafv2_web_acl_rule.managed["common"].statement[0].managed_rule_group_statement[0].rule_action_override) == 2 && aws_wafv2_web_acl_rule.managed["common"].statement[0].managed_rule_group_statement[0].version == "Version_1.0" && aws_wafv2_web_acl_rule.managed["anti_ddos"].priority == 100
    error_message = "A set can count only, and single rules can change."
  }

  assert {
    condition     = aws_wafv2_web_acl_rule.managed["bot_control"].statement[0].managed_rule_group_statement[0].managed_rule_group_configs[0].aws_managed_rules_bot_control_rule_set[0].inspection_level == "TARGETED" && aws_wafv2_web_acl_rule.managed["anti_ddos"].statement[0].managed_rule_group_statement[0].managed_rule_group_configs[0].aws_managed_rules_anti_ddos_rule_set[0].client_side_action_config[0].challenge[0].usage_of_action == "DISABLED" && aws_wafv2_web_acl_rule.managed["account_takeover"].statement[0].managed_rule_group_statement[0].managed_rule_group_configs[0].aws_managed_rules_atp_rule_set[0].login_path == "/login" && aws_wafv2_web_acl_rule.managed["account_creation"].statement[0].managed_rule_group_statement[0].managed_rule_group_configs[0].aws_managed_rules_acfp_rule_set[0].registration_page_path == "/signup"
    error_message = "The paid sets must get their settings."
  }

  assert {
    condition     = length(aws_wafv2_web_acl_association.this) == 1 && length(aws_wafv2_web_acl_rule.rule_group["team"].override_action[0].count) == 1 && length(aws_wafv2_api_key.this) == 1 && length(aws_wafv2_ip_set.this) == 4 && aws_wafv2_web_acl.this.association_config[0].request_body[0].api_gateway[0].default_size_inspection_limit == "KB_32"
    error_message = "Protected resources, foreign groups and limits must work."
  }

  assert {
    condition     = output.log_group_name == "aws-waf-logs-shop-dev-web" && length(aws_wafv2_web_acl_logging_configuration.this[0].redacted_fields) == 3 && length(aws_wafv2_web_acl_logging_configuration.this[0].logging_filter[0].filter) == 1 && jsonencode(keys(output.alarm_arns)) == jsonencode(["blocked_requests"]) && local.alarms["blocked_requests"].dimensions["Region"] == "eu-west-1"
    error_message = "The log must hide secrets, and the alarm must exist."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = length(aws_wafv2_rule_group.own) + length(aws_wafv2_ip_set.this) + length(aws_wafv2_web_acl_logging_configuration.this) == 0 && length(aws_wafv2_web_acl_rule.managed) == 3
    error_message = "The extras must go again."
  }
}

run "uploads" {
  command   = apply
  state_key = "uploads"

  variables {
    upload_paths  = ["/Upload", "/api/files"]
    managed_rules = { common = { actions = { NoUserAgent_HEADER = "count" } }, ip_reputation = {} }
  }

  assert {
    condition     = { for rule in aws_wafv2_web_acl_rule.managed["common"].statement[0].managed_rule_group_statement[0].rule_action_override : rule.name => length(rule.action_to_use[0].count) } == { NoUserAgent_HEADER = 1, SizeRestrictions_BODY = 1 } && length(aws_wafv2_web_acl_rule.managed["ip_reputation"].statement[0].managed_rule_group_statement[0].rule_action_override) == 0
    error_message = "AWS must only count large bodies, and only in the set common."
  }

  assert {
    condition     = one(jsondecode(aws_wafv2_rule_group.own[0].rules_json)).Name == "large-bodies" && keys(one(jsondecode(aws_wafv2_rule_group.own[0].rules_json)).Action) == ["Block"] && one(jsondecode(aws_wafv2_rule_group.own[0].rules_json)).Statement.AndStatement.Statements[0].SizeConstraintStatement.Size == 8192 && one(jsondecode(aws_wafv2_rule_group.own[0].rules_json)).Statement.AndStatement.Statements[0].SizeConstraintStatement.FieldToMatch.Body.OversizeHandling == "MATCH"
    error_message = "The own rule must block bodies above 8 KB, also those that WAF sees only in part."
  }

  assert {
    condition     = [for statement in one(jsondecode(aws_wafv2_rule_group.own[0].rules_json)).Statement.AndStatement.Statements[1].NotStatement.Statement.OrStatement.Statements : statement.ByteMatchStatement.SearchString] == ["/upload", "/api/files"]
    error_message = "Only the upload paths are left out."
  }
}

run "one_upload_path_and_only_counting" {
  command   = apply
  state_key = "one_upload"

  variables {
    upload_paths  = ["/upload"]
    managed_rules = { common = { count_only = true, actions = { SizeRestrictions_BODY = "captcha" } } }
  }

  assert {
    condition     = one(jsondecode(aws_wafv2_rule_group.own[0].rules_json)).Statement.AndStatement.Statements[1].NotStatement.Statement.ByteMatchStatement.SearchString == "/upload" && keys(one(jsondecode(aws_wafv2_rule_group.own[0].rules_json)).Action) == ["Count"] && length(aws_wafv2_web_acl_rule.managed["common"].statement[0].managed_rule_group_statement[0].rule_action_override[0].action_to_use[0].captcha) == 1
    error_message = "One path needs no list, count_only counts here too, and your own action wins."
  }
}

run "upload_path_fails" {
  command = plan

  variables {
    upload_paths = ["upload"]
  }

  expect_failures = [var.upload_paths]
}

run "upload_rule_name_fails" {
  command = plan

  variables {
    upload_paths = ["/upload"]
    rules        = { large-bodies = { priority = 1, conditions = [{ field = "path", values = ["/a"] }] } }
  }

  expect_failures = [var.upload_paths]
}

run "block_everything_else" {
  command = apply

  variables {
    default_action     = "block"
    managed_rules      = {}
    only_countries     = ["DE", "AT"]
    own_rules_capacity = 100
    logs               = { create = true, destination = { arn = "arn:aws:s3:::aws-waf-logs-shop" }, hidden_headers = [] }
  }

  assert {
    condition     = length(aws_wafv2_web_acl.this.default_action[0].block) == 1 && jsondecode(aws_wafv2_rule_group.own[0].rules_json)[0].Statement.NotStatement.Statement.GeoMatchStatement.CountryCodes == ["AT", "DE"] && aws_wafv2_rule_group.own[0].capacity == 100 && length(module.log_group) == 0 && aws_wafv2_web_acl_logging_configuration.this[0].log_destination_configs == toset(["arn:aws:s3:::aws-waf-logs-shop"])
    error_message = "A closed app and a bucket for logs must work."
  }
}

run "cloudfront" {
  command = apply

  variables {
    scope         = "cloudfront"
    body_limit_kb = 64
    alarms        = { create = true, thresholds = { blocked_requests = 1 } }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "us-east-1" }
  }

  assert {
    condition     = aws_wafv2_web_acl.this.scope == "CLOUDFRONT" && aws_wafv2_web_acl.this.association_config[0].request_body[0].cloudfront[0].default_size_inspection_limit == "KB_64" && !contains(keys(local.alarms["blocked_requests"].dimensions), "Region")
    error_message = "CloudFront must have its own scope, limit and metric."
  }
}

run "cloudfront_in_wrong_region" {
  command = plan

  variables {
    scope = "cloudfront"
  }

  expect_failures = [data.aws_region.current]
}

run "too_much_capacity" {
  command = plan

  variables {
    managed_rules      = { anti_ddos = {}, ip_reputation = {}, anonymous_ip = {}, known_bad_inputs = {}, common = {}, admin_protection = {}, sql_database = {}, linux = {}, posix = {}, windows = {}, php = {}, wordpress = {}, account_creation = { login = { path = "/l", registration_page = "/r" } }, account_takeover = { login = { path = "/l" } }, bot_control = {} }
    own_rules_capacity = 5000
    blocked_countries  = ["KP"]
  }

  expect_failures = [aws_wafv2_web_acl.this]
}

run "application_fails" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(100) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "scope_fails" {
  command = plan

  variables {
    scope = "global"
  }

  expect_failures = [var.scope]
}

run "association_cloudfront_fails" {
  command = plan

  variables {
    scope            = "cloudfront"
    association_arns = { a = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/a/0" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "us-east-1" }
  }

  expect_failures = [var.association_arns]
}

run "association_arn_fails" {
  command = plan

  variables {
    association_arns = { a = "arn:aws:s3:::a" }
  }

  expect_failures = [var.association_arns]
}

run "association_of_other_services" {
  command = plan

  variables {
    association_arns = {
      runner = "arn:aws:apprunner:eu-west-1:111122223333:service/shop/8fe1e10304f84fd2b0df550fe98a71fa"
      access = "arn:aws:ec2:eu-west-1:111122223333:verified-access-instance/vai-0123456789abcdef0"
    }
  }

  assert {
    condition     = length(aws_wafv2_web_acl_association.this) == 2
    error_message = "App Runner and Verified Access can have a web ACL too."
  }
}

run "association_of_a_server_fails" {
  command = plan

  variables {
    association_arns = { server = "arn:aws:ec2:eu-west-1:111122223333:instance/i-0123456789abcdef0" }
  }

  expect_failures = [var.association_arns]
}

run "default_action_fails" {
  command = plan

  variables {
    default_action = "count"
  }

  expect_failures = [var.default_action]
}

run "managed_name_fails" {
  command = plan

  variables {
    managed_rules = { core = {} }
  }

  expect_failures = [var.managed_rules]
}

run "managed_action_fails" {
  command = plan

  variables {
    managed_rules = { common = { actions = { a = "drop" } } }
  }

  expect_failures = [var.managed_rules]
}

run "managed_settings_fails" {
  command = plan

  variables {
    managed_rules = { common = { bot_control = {} } }
  }

  expect_failures = [var.managed_rules]
}

run "managed_login_missing_fails" {
  command = plan

  variables {
    managed_rules = { account_takeover = {} }
  }

  expect_failures = [var.managed_rules]
}

run "managed_level_fails" {
  command = plan

  variables {
    managed_rules = { bot_control = { bot_control = { level = "ALL" } } }
  }

  expect_failures = [var.managed_rules]
}

run "managed_login_fails" {
  command = plan

  variables {
    managed_rules = { account_takeover = { login = { path = "login" } } }
  }

  expect_failures = [var.managed_rules]
}

run "allowed_ips_fails" {
  command = plan

  variables {
    allowed_ips = ["203.0.113.7"]
  }

  expect_failures = [var.allowed_ips]
}

run "blocked_ips_fails" {
  command = plan

  variables {
    blocked_ips = ["0.0.0.0/0"]
  }

  expect_failures = [var.blocked_ips]
}

run "blocked_countries_fails" {
  command = plan

  variables {
    blocked_countries = ["Germany"]
  }

  expect_failures = [var.blocked_countries]
}

run "only_countries_fails" {
  command = plan

  variables {
    only_countries = ["de"]
  }

  expect_failures = [var.only_countries]
}

run "both_countries_fails" {
  command = plan

  variables {
    only_countries    = ["DE"]
    blocked_countries = ["KP"]
  }

  expect_failures = [var.only_countries]
}

run "fifty_countries" {
  command = plan

  variables {
    only_countries = [for number in range(50) : "${substr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", floor(number / 26), 1)}${substr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", number % 26, 1)}"]
  }

  assert {
    condition     = length(jsondecode(local.own_rules_json)[0].Statement.NotStatement.Statement.GeoMatchStatement.CountryCodes) == 50
    error_message = "AWS takes 50 countries in one rule."
  }
}

run "too_many_countries_fails" {
  command = plan

  variables {
    only_countries = [for number in range(51) : "${substr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", floor(number / 26), 1)}${substr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", number % 26, 1)}"]
  }

  expect_failures = [var.only_countries]
}

run "too_many_blocked_countries_fails" {
  command = plan

  variables {
    blocked_countries = [for number in range(51) : "${substr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", floor(number / 26), 1)}${substr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", number % 26, 1)}"]
  }

  expect_failures = [var.blocked_countries]
}

run "rate_limit_fails" {
  command = plan

  variables {
    rate_limits = { a = { limit = 9 } }
  }

  expect_failures = [var.rate_limits]
}

run "four_rate_limits" {
  command = plan

  variables {
    rate_limits = { for name in ["a", "b", "c", "d"] : name => { limit = 100 } }
  }

  assert {
    condition     = length(jsondecode(local.own_rules_json)) == 4
    error_message = "AWS takes four rate limits in one rule group."
  }
}

run "five_rate_limits_fail" {
  command = plan

  variables {
    rate_limits = { for name in ["a", "b", "c", "d", "e"] : name => { limit = 100 } }
  }

  expect_failures = [var.rate_limits]
}

run "rate_path_fails" {
  command = plan

  variables {
    rate_limits = { a = { limit = 10, paths = ["login"] } }
  }

  expect_failures = [var.rate_limits]
}

run "rule_action_fails" {
  command = plan

  variables {
    rules = { a = { priority = 1, action = "drop", conditions = [{ field = "path", values = ["/"] }] } }
  }

  expect_failures = [var.rules]
}

run "rule_priority_twice_fails" {
  command = plan

  variables {
    rules = { a = { priority = 1, conditions = [{ field = "path", values = ["/"] }] }, b = { priority = 1, conditions = [{ field = "path", values = ["/"] }] } }
  }

  expect_failures = [var.rules]
}

run "rule_field_fails" {
  command = plan

  variables {
    rules = { a = { priority = 1, conditions = [{ field = "host", values = ["a"] }] } }
  }

  expect_failures = [var.rules]
}

run "rule_values_fails" {
  command = plan

  variables {
    rules = { a = { priority = 1, conditions = [{ field = "path" }] } }
  }

  expect_failures = [var.rules]
}

run "rule_compare_fails" {
  command = plan

  variables {
    rules = { a = { priority = 1, conditions = [{ field = "country", compare = "contains", values = ["DE"] }] } }
  }

  expect_failures = [var.rules]
}

run "rule_ip_fails" {
  command = plan

  variables {
    rules = { a = { priority = 1, conditions = [{ field = "ip", values = ["office"] }] } }
  }

  expect_failures = [var.rules]
}

run "rule_number_fails" {
  command = plan

  variables {
    rules = { a = { priority = 1, conditions = [{ field = "body", compare = "larger_than", values = ["big"] }] } }
  }

  expect_failures = [var.rules]
}

run "ip_set_fails" {
  command = plan

  variables {
    ip_sets = { office = [] }
  }

  expect_failures = [var.ip_sets]
}

run "own_rules_capacity_fails" {
  command = plan

  variables {
    own_rules_capacity = 0
  }

  expect_failures = [var.own_rules_capacity]
}

run "rule_group_fails" {
  command = plan

  variables {
    rule_groups = { a = { arn = "x", priority = 600 } }
  }

  expect_failures = [var.rule_groups]
}

run "rule_group_priority_fails" {
  command = plan

  variables {
    rule_groups = { a = { arn = "arn:aws:wafv2:eu-west-1:111122223333:regional/rulegroup/a/0", priority = 600 }, b = { arn = "arn:aws:wafv2:eu-west-1:111122223333:regional/rulegroup/b/0", priority = 600 } }
  }

  expect_failures = [var.rule_groups]
}

run "client_ip_header_fails" {
  command = plan

  variables {
    client_ip_header = "a b"
  }

  expect_failures = [var.client_ip_header]
}

run "block_page_fails" {
  command = plan

  variables {
    block_page = { body = "" }
  }

  expect_failures = [var.block_page]
}

run "body_limit_fails" {
  command = plan

  variables {
    body_limit_kb = 8
  }

  expect_failures = [var.body_limit_kb]
}

run "token_domains_fails" {
  command = plan

  variables {
    token_domains = ["Example"]
  }

  expect_failures = [var.token_domains]
}

run "captcha_key_domains_fails" {
  command = plan

  variables {
    captcha_key_domains = ["x"]
  }

  expect_failures = [var.captcha_key_domains]
}

run "logs_retention_fails" {
  command = plan

  variables {
    logs = { retention_in_days = 2 }
  }

  expect_failures = [var.logs]
}

run "logs_destination_fails" {
  command = plan

  variables {
    logs = { destination = { arn = "arn:aws:s3:::logs" } }
  }

  expect_failures = [var.logs]
}

run "logs_actions_fails" {
  command = plan

  variables {
    logs = { actions = ["DROP"] }
  }

  expect_failures = [var.logs]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "kms_key_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    logs = { create = true }
  }

  expect_failures = [var.kms_key_arn]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_fails" {
  command = plan

  variables {
    alarms = { thresholds = { blocked_requests = 0 } }
  }

  expect_failures = [var.alarms]
}

run "amplify_needs_the_scope_of_cloudfront" {
  command = plan

  variables {
    scope            = "regional"
    association_arns = { site = "arn:aws:amplify:us-east-1:111122223333:apps/d1a2b3c4e5" }
  }

  expect_failures = [var.association_arns]
}
