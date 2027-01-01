mock_provider "aws" {
  mock_resource "aws_amplify_app" {
    defaults = {
      id             = "d1abc"
      arn            = "arn:aws:amplify:eu-west-1:111122223333:apps/d1abc"
      default_domain = "d1abc.amplifyapp.com"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "web"
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_amplify_app.this.name == "shop-dev-web" && aws_amplify_app.this.platform == "WEB" && aws_amplify_app.this.repository == null && aws_amplify_app.this.iam_service_role_arn == null && length(aws_amplify_app.this.custom_rule) == 0 && aws_amplify_app.this.cache_config[0].type == "AMPLIFY_MANAGED"
    error_message = "Only a static app may exist, without Git or a role."
  }

  assert {
    condition     = aws_amplify_app.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-web", ManagedBy = "Terraform" }) && keys(aws_amplify_branch.this) == ["main"] && !aws_amplify_branch.this["main"].enable_auto_build && !aws_amplify_branch.this["main"].enable_performance_mode && !aws_amplify_branch.this["main"].enable_skew_protection && aws_amplify_branch.this["main"].stage == null && aws_amplify_branch.this["main"].ttl == null && aws_amplify_branch.this["main"].tags["Name"] == "shop-dev-web-main" && length(aws_amplify_domain_association.this) == 0
    error_message = "One branch must be ready for the CI/CD, and Amplify must build nothing."
  }

  assert {
    condition     = nonsensitive(aws_amplify_app.this.access_token == null && aws_amplify_app.this.oauth_token == null && aws_amplify_app.this.basic_auth_credentials == null)
    error_message = "No secret may reach the state."
  }

  assert {
    condition     = output.id == "d1abc" && output.arn == "arn:aws:amplify:eu-west-1:111122223333:apps/d1abc" && endswith(output.branch_urls["main"], ".d1abc.amplifyapp.com") && length(output.alarm_arns) + length(output.dns_records) == 0
    error_message = "Outputs must fit."
  }

  assert {
    condition     = jsonencode(output.deploy_statements) == jsonencode({ DeployWebsite = { actions = ["amplify:CreateDeployment", "amplify:StartDeployment"], resources = ["arn:aws:amplify:eu-west-1:111122223333:apps/d1abc/branches/*"] }, WatchDeployment = { actions = ["amplify:GetJob", "amplify:StopJob"], resources = ["arn:aws:amplify:eu-west-1:111122223333:apps/d1abc/branches/*/jobs/*"] } })
    error_message = "The CI/CD may deploy only to this app."
  }
}

run "app_every_field" {
  command = apply

  variables {
    tags             = { Team = "web", Name = "x" }
    description      = "Shop"
    custom_headers   = "customHeaders: []"
    cache_by_cookies = false
    redirects        = [{ source = "https://example.com", target = "https://www.example.com" }, { source = "/<*>", target = "/index.html", status = "404-200", condition = "<DE>" }]
  }

  assert {
    condition     = aws_amplify_app.this.description == "Shop" && aws_amplify_app.this.custom_headers == "{\"customHeaders\":[]}" && aws_amplify_app.this.cache_config[0].type == "AMPLIFY_MANAGED_NO_COOKIES" && aws_amplify_app.this.tags["Team"] == "web" && aws_amplify_app.this.tags["Name"] == "shop-dev-web"
    error_message = "Every field must be passed."
  }

  assert {
    condition     = aws_amplify_app.this.custom_rule[0].source == "https://example.com" && aws_amplify_app.this.custom_rule[0].target == "https://www.example.com" && aws_amplify_app.this.custom_rule[0].status == "302" && aws_amplify_app.this.custom_rule[0].condition == null && aws_amplify_app.this.custom_rule[1].source == "/<*>" && aws_amplify_app.this.custom_rule[1].status == "404-200" && aws_amplify_app.this.custom_rule[1].condition == "<DE>"
    error_message = "Redirects must keep their order."
  }
}

run "headers_are_sent_as_a_map" {
  command = apply

  variables {
    custom_headers = "customHeaders: [{ pattern: '**', headers: [{ key: X-Frame-Options, value: DENY }] }]"
  }

  assert {
    condition     = jsondecode(aws_amplify_app.this.custom_headers) == { customHeaders = [{ pattern = "**", headers = [{ key = "X-Frame-Options", value = "DENY" }] }] }
    error_message = "Amplify refuses headers without customHeaders at the top."
  }
}

run "no_headers" {
  command = plan

  assert {
    condition     = length(terraform_data.headers) == 0
    error_message = "Without headers nothing may be kept about them."
  }
}

run "branches" {
  command = apply

  variables {
    branches = { main = { description = "Live", display_name = "live", stage = "PRODUCTION", performance_mode = true, skew_protection = true, ttl_seconds = 60 }, "feature/x" = { display_name = "x" } }
  }

  assert {
    condition     = aws_amplify_branch.this["main"].app_id == "d1abc" && aws_amplify_branch.this["main"].branch_name == "main" && aws_amplify_branch.this["main"].description == "Live" && aws_amplify_branch.this["main"].display_name == "live" && aws_amplify_branch.this["main"].stage == "PRODUCTION" && aws_amplify_branch.this["main"].enable_performance_mode && aws_amplify_branch.this["main"].enable_skew_protection && aws_amplify_branch.this["main"].ttl == "60"
    error_message = "Every field must be passed."
  }

  assert {
    condition     = output.branch_urls == tomap({ main = "https://live.d1abc.amplifyapp.com", "feature/x" = "https://x.d1abc.amplifyapp.com" })
    error_message = "Each branch must have its address."
  }
}

run "domains" {
  command = apply

  variables {
    branches = { main = {}, dev = {} }
    domains  = { "example.com" = { subdomains = { "" = "main", www = "main", dev = "dev" } }, "example.org" = { subdomains = { www = "main" }, certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/1", wait_for_verification = false } }
  }

  assert {
    condition     = aws_amplify_domain_association.this["example.com"].app_id == "d1abc" && aws_amplify_domain_association.this["example.com"].domain_name == "example.com" && aws_amplify_domain_association.this["example.com"].certificate_settings[0].type == "AMPLIFY_MANAGED" && aws_amplify_domain_association.this["example.com"].wait_for_verification && { for item in aws_amplify_domain_association.this["example.com"].sub_domain : item.prefix => item.branch_name } == { "" = "main", dev = "dev", www = "main" }
    error_message = "The domain must use a certificate of Amplify."
  }

  assert {
    condition     = aws_amplify_domain_association.this["example.org"].certificate_settings[0].type == "CUSTOM" && aws_amplify_domain_association.this["example.org"].certificate_settings[0].custom_certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/1" && !aws_amplify_domain_association.this["example.org"].wait_for_verification
    error_message = "Every field must be passed."
  }

  assert {
    condition     = length(output.dns_records["example.com"].subdomains) == 3
    error_message = "There must be a record for each prefix."
  }
}

run "on" {
  state_key = "onoff"
  command   = apply

  variables {
    branches = { main = {}, dev = {} }
    domains  = { "example.com" = { subdomains = { www = "main" } } }
  }

  assert {
    condition     = length(aws_amplify_branch.this) == 2 && length(aws_amplify_domain_association.this) == 1
    error_message = "Everything must exist."
  }
}

run "off" {
  state_key = "onoff"
  command   = apply

  variables {
    branches = {}
  }

  assert {
    condition     = length(aws_amplify_branch.this) + length(aws_amplify_domain_association.this) == 0 && aws_amplify_app.this.id == "d1abc"
    error_message = "The extra parts must go, and the app stay."
  }
}

run "null_inputs" {
  command = plan

  variables {
    redirects        = null
    cache_by_cookies = null
    branches         = null
    domains          = null
    alarms           = null
    tags             = null
  }

  assert {
    condition     = keys(aws_amplify_branch.this) == ["main"] && length(aws_amplify_domain_association.this) == 0
    error_message = "null must behave as not set."
  }
}

run "null_fields" {
  command = plan

  variables {
    redirects = [{ source = "/a", target = "/b", status = null, condition = null }]
    branches  = { main = { description = null, display_name = null, stage = null, performance_mode = null, skew_protection = null, ttl_seconds = null } }
    domains   = { "example.com" = { subdomains = { www = "main" }, certificate_arn = null, wait_for_verification = null } }
  }

  assert {
    condition     = !aws_amplify_branch.this["main"].enable_skew_protection && aws_amplify_app.this.custom_rule[0].status == "302" && aws_amplify_domain_association.this["example.com"].wait_for_verification
    error_message = "null must behave as not set."
  }
}

run "limits" {
  command = plan

  variables {
    name        = join("", [for n in range(182) : "a"])
    description = format("%01000d", 1)
    redirects   = [{ source = format("%02048d", 1), target = format("%02048d", 1), status = "200" }]
    branches    = { for n in range(50) : "b${n}" => { ttl_seconds = 0 } }
  }

  assert {
    condition     = length(aws_amplify_branch.this) == 50 && length(aws_amplify_app.this.name) == 191
    error_message = "The highest accepted values must work."
  }
}

run "rejects_redirect_domain_with_path" {
  command = plan

  variables {
    redirects = [{ source = "https://example.com/page", target = "/b" }]
  }

  expect_failures = [var.redirects]
}

run "alarms_on" {
  command = apply

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:alerts" }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "server_errors" && local.alarms["server_errors"].threshold == 10 && local.alarms["server_errors"].dimensions.App == "d1abc" && local.alarms["server_errors"].metric_name == "5xxErrors" && local.alarms["server_errors"].statistic == "Sum" && local.alarms["server_errors"].namespace == "AWS/AmplifyHosting"
    error_message = "Only the alarm with a default may exist."
  }
}

run "alarms_with_thresholds" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { server_errors = 1, client_errors = 100, latency = 2.5, requests = 100000 } }
  }

  assert {
    condition     = local.alarms["server_errors"].threshold == 1 && local.alarms["client_errors"].metric_name == "4xxErrors" && local.alarms["client_errors"].threshold == 100 && local.alarms["latency"].metric_name == "Latency" && local.alarms["latency"].extended_statistic == "p90" && local.alarms["latency"].statistic == null && local.alarms["latency"].threshold == 2.5 && local.alarms["requests"].metric_name == "Requests" && local.alarms["requests"].statistic == "Sum"
    error_message = "Each alarm must have its metric and threshold."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.comparison_operator == "GreaterThanOrEqualToThreshold" && alarm.treat_missing_data == "notBreaching" && alarm.evaluation_periods == 3 && alarm.datapoints_to_alarm == 2])
    error_message = "Two bad periods of three must be needed."
  }
}

run "alarms_off" {
  command = plan

  variables {
    name = "web"
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "Alarms must be off by default."
  }
}

run "alarms_disabled" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["server_errors"] }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "disabled must win."
  }
}

run "rejects_application" {
  command = plan

  variables {
    application = "a b"
  }

  expect_failures = [var.application]
}

run "rejects_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "rejects_name" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "rejects_long_name" {
  command = plan

  variables {
    application = "shop"
    environment = "dev"
    name        = join("", [for n in range(183) : "a"])
  }

  expect_failures = [var.name]
}

run "rejects_many_tags" {
  command = plan

  variables {
    tags = { for n in range(47) : "k${n}" => "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_tag_key" {
  command = plan

  variables {
    tags = { "a*b" = "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_aws_tag" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "rejects_description" {
  command = plan

  variables {
    description = ""
  }

  expect_failures = [var.description]
}

run "rejects_headers" {
  command = plan

  variables {
    custom_headers = "a: b"
  }

  expect_failures = [var.custom_headers]
}

run "rejects_redirect_status" {
  command = plan

  variables {
    redirects = [{ source = "/a", target = "/b", status = "307" }]
  }

  expect_failures = [var.redirects]
}

run "rejects_redirect_source" {
  command = plan

  variables {
    redirects = [{ source = "", target = "/b" }]
  }

  expect_failures = [var.redirects]
}

run "rejects_branch_name" {
  command = plan

  variables {
    branches = { "a b" = {} }
  }

  expect_failures = [var.branches]
}

run "rejects_branch_many" {
  command = plan

  variables {
    branches = { for n in range(51) : "b${n}" => {} }
  }

  expect_failures = [var.branches]
}

run "rejects_branch_null" {
  command = plan

  variables {
    branches = { main = null }
  }

  expect_failures = [var.branches]
}

run "rejects_branch_stage" {
  command = plan

  variables {
    branches = { main = { stage = "PROD" } }
  }

  expect_failures = [var.branches]
}

run "rejects_branch_display_name" {
  command = plan

  variables {
    branches = { main = { display_name = "Live" } }
  }

  expect_failures = [var.branches]
}

run "rejects_branch_ttl" {
  command = plan

  variables {
    branches = { main = { ttl_seconds = -1 } }
  }

  expect_failures = [var.branches]
}

run "rejects_branch_description" {
  command = plan

  variables {
    branches = { main = { description = "" } }
  }

  expect_failures = [var.branches]
}

run "rejects_domain_name" {
  command = plan

  variables {
    branches = { main = {} }
    domains  = { "https://example.com" = { subdomains = { www = "main" } } }
  }

  expect_failures = [var.domains]
}

run "rejects_domain_null" {
  command = plan

  variables {
    domains = { "example.com" = null }
  }

  expect_failures = [var.domains]
}

run "rejects_domain_no_subdomain" {
  command = plan

  variables {
    branches = { main = {} }
    domains  = { "example.com" = { subdomains = {} } }
  }

  expect_failures = [var.domains]
}

run "rejects_domain_unknown_branch" {
  command = plan

  variables {
    branches = { main = {} }
    domains  = { "example.com" = { subdomains = { www = "dev" } } }
  }

  expect_failures = [var.domains]
}

run "rejects_domain_certificate_region" {
  command = plan

  variables {
    branches = { main = {} }
    domains  = { "example.com" = { subdomains = { www = "main" }, certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/1" } }
  }

  expect_failures = [var.domains]
}

run "rejects_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "rejects_alarm_disabled" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "rejects_alarm_threshold_key" {
  command = plan

  variables {
    alarms = { thresholds = { x = 1 } }
  }

  expect_failures = [var.alarms]
}

run "rejects_alarm_threshold_zero" {
  command = plan

  variables {
    alarms = { thresholds = { latency = 0 } }
  }

  expect_failures = [var.alarms]
}

