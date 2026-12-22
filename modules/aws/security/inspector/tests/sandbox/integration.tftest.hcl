provider "aws" {}

variables {
  application = "inspector-sbx"
  environment = "dev"
  name        = "scan"
  scan_types  = ["EC2"]
}

run "scanning_and_filters" {
  variables {
    filters = {
      critical = { match = { severity = [{ value = "CRITICAL" }] } }

      accepted = {
        suppress = true
        reason   = "Sandbox test."
        match = {
          inspector_score   = [{ min = 0, max = 1 }]
          first_observed_at = [{ start = "2026-01-01T00:00:00Z", end = "2026-01-02T00:00:00Z" }]
          resource_tags     = [{ key = "sandbox", value = "true" }]
        }
        packages = [{ name = "openssl", epoch = 0 }]
      }
    }
  }

  assert {
    condition     = alltrue([for key in ["critical", "accepted"] : can(regex(":inspector2:.*filter/", output.filter_arns[key]))])
    error_message = "Inspector must return the ARN of each filter."
  }
}
