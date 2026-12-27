provider "aws" {
  region = "us-east-1"
}

variables {
  application = "waf-sbx"
  environment = "dev"
  name        = "login"
}

run "login_sets_for_cloudfront" {
  variables {
    scope = "cloudfront"

    managed_rules = {
      account_takeover = {
        login = { path = "^/(de|en)/login$", regex = true, response = { success_codes = [200], failure_codes = [401, 403] } }
      }

      account_creation = {
        login = {
          path              = "/signup"
          registration_page = "/signup-form"
          address_fields    = ["/address/street", "/address/city"]
          phone_fields      = ["/phone"]
          response          = { success_texts = ["Welcome"], failure_texts = ["Try again"] }
        }
      }
    }
  }

  assert {
    condition     = strcontains(output.arn, ":global/webacl/") && length(aws_wafv2_web_acl_rule.managed) == 2
    error_message = "AWS must accept both login sets with their answer checks."
  }
}
