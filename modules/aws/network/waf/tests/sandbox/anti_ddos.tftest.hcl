provider "aws" {}

variables {
  application = "waf-sbx"
  environment = "dev"
  name        = "ddos"
}

run "anti_ddos_with_the_defaults" {
  variables {
    managed_rules = { anti_ddos = {} }
  }

  assert {
    condition     = strcontains(output.arn, ":regional/webacl/") && aws_wafv2_web_acl_rule.managed["anti_ddos"].web_acl_arn == output.arn
    error_message = "AWS must accept anti_ddos with the default pattern for requests without a challenge."
  }
}

run "anti_ddos_no_change" {
  command = plan

  variables {
    managed_rules = { anti_ddos = {} }
  }

  assert {
    condition     = output.arn == run.anti_ddos_with_the_defaults.arn
    error_message = "A second plan must change nothing."
  }
}

run "anti_ddos_with_own_patterns" {
  variables {
    managed_rules = {
      anti_ddos = { anti_ddos = { block_sensitivity = "MEDIUM", challenge_sensitivity = "LOW", challenge_exempt = ["\\/api(\\/|$)", "\\.(json|xml)$"] } }
    }
  }

  assert {
    condition     = output.arn == run.anti_ddos_with_the_defaults.arn
    error_message = "AWS must accept several patterns, and the web ACL must stay."
  }
}

run "anti_ddos_without_a_challenge" {
  variables {
    managed_rules = { anti_ddos = { anti_ddos = { challenge = false } } }
  }

  assert {
    condition     = output.arn == run.anti_ddos_with_the_defaults.arn
    error_message = "AWS must accept anti_ddos without a challenge and without patterns."
  }
}
