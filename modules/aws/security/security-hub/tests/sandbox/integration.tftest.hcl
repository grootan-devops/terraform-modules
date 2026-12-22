provider "aws" {}

variables {
  application = "securityhub-sbx"
  environment = "dev"
  name        = "hub"
}

run "security_hub" {
  assert {
    condition     = can(regex(":securityhub:", output.arn))
    error_message = "Security Hub must return its ARN."
  }
}

run "aggregation_and_rule" {
  variables {
    aggregation = {}

    automation_rules = {
      hide = {
        description   = "Sandbox test."
        order         = 1
        enabled       = false
        update        = { status_id = 3, comment = "Sandbox test." }
        criteria_json = "{\"CompositeFilters\":[{\"StringFilters\":[{\"FieldName\":\"metadata.product.name\",\"Filter\":{\"Comparison\":\"EQUALS\",\"Value\":\"GuardDuty\"}}]}]}"
      }
    }
  }

  assert {
    condition     = output.arn == run.security_hub.arn
    error_message = "Security Hub must stay the same when more is added."
  }
}
