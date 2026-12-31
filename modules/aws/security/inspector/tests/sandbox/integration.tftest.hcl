provider "aws" {}

variables {
  application = "inspector-sbx"
  environment = "dev"
  name        = "scan"
  scan_types  = ["EC2"]
}

run "scanning_and_filters" {
  variables {
    cis_scans = {
      weekly  = { instance_tags = { inspector-sbx = ["none"] }, level = 2 }
      daily   = { instance_tags = { inspector-sbx = ["none"] }, every = "day", time_zone = "Europe/Berlin" }
      monthly = { instance_tags = { inspector-sbx = ["none"] }, every = "month", on_weekdays = ["MONDAY"] }
    }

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

  assert {
    condition     = alltrue([for scan in aws_cloudcontrolapi_resource.cis_scan : can(regex("/cis-configuration/", scan.id))])
    error_message = "Inspector must accept a CIS scan with each kind of schedule."
  }
}

run "changed_cis_scan" {
  variables {
    cis_scans = { weekly = { instance_tags = { inspector-sbx = ["none", "also-none"] }, on_weekdays = ["MONDAY", "FRIDAY"] } }
  }

  assert {
    condition     = toset(jsondecode(aws_cloudcontrolapi_resource.cis_scan["weekly"].properties).Schedule.Weekly.Days) == toset(["MON", "FRI"])
    error_message = "Inspector must have the new days."
  }
}
