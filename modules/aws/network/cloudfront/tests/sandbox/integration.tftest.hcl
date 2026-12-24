provider "aws" {
  region = "us-east-1"
}

variables {
  application = "cdn-sbx"
  environment = "dev"
  name        = "test"
}

run "site" {
  variables {
    origins = {
      web = { type = "web", domain_name = "example.com" }
    }

    default_behavior          = { methods = "read", cache = "short", response_headers = "own", functions = { request = "same" } }
    cache_policies            = { short = { default_seconds = 60, max_seconds = 300 } }
    response_headers_policies = { own = { frames = "DENY" } }
    functions                 = { same = { code = "function handler(event) { return event.request; }" } }
    encryption                = "aws_key"
    logs                      = { create = true }
    alarms                    = { create = true }
  }

  assert {
    condition     = endswith(output.domain_name, ".cloudfront.net") && length(output.alarm_arns) == 3 && output.log_group_name != null
    error_message = "AWS must accept the site, its policies, the function, the logs and the alarms."
  }
}
