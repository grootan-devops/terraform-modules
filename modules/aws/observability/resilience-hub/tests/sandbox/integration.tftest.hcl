provider "aws" {}

variables {
  application = "resil-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "everything" {
  variables {
    kms_key_arn = run.setup_kms.arn

    policies = {
      tier1 = {
        availability_target     = 99.95
        minutes_between_backups = 60
        multi_az                = { approach = "ACTIVE_ACTIVE", rpo_minutes = 5, rto_minutes = 10 }
        multi_region            = { approach = "PILOT_LIGHT", rpo_minutes = 60, rto_minutes = 120 }
      }
    }

    systems = {
      shop = { user_journeys = { "path-to-purchase" = { policy = "tier1" } } }
    }

    services = {
      api = {
        regions    = [split(":", run.setup_kms.arn)[3]]
        policy     = "tier1"
        systems    = { shop = ["path-to-purchase"] }
        sources    = { tags = { tags = { Application = ["resil-sbx"] } } }
        functions  = { take-order = {} }
        assertions = { data = "Losing an order is not acceptable." }
      }
    }

    alarms = { create = true }

    encryption        = "customer_key"
    failure_test_logs = { create = false }

    failure_tests = {
      wait = {
        description            = "Only waits"
        run_without_stop_alarm = true
        actions                = { wait = { id = "aws:fis:wait", parameters = { duration = "PT1M" } } }
      }

      zone = {
        description            = "Never started. AWS checks the parameters"
        run_without_stop_alarm = true
        ready_made             = { type = "ZONE_OUTAGE", zone = "${split(":", run.setup_kms.arn)[3]}a", minutes = 1, tags = { Application = "resil-sbx" } }
      }

      region = {
        description            = "Never started. AWS checks the parameters"
        run_without_stop_alarm = true
        ready_made             = { type = "REGION_DISCONNECT", region = "us-west-2", minutes = 1, tags = { Application = "resil-sbx" } }
      }

      dependency = {
        description            = "Never started. AWS checks the parameters"
        run_without_stop_alarm = true
        ready_made             = { type = "DEPENDENCY_OUTAGE", dependencies = ["example.com"], minutes = 1, tags = { Application = "resil-sbx" } }
      }
    }
  }

  assert {
    condition     = can(regex(":resiliencehub:.*:service/", output.service_arns["api"])) && can(regex(":policy/", output.policy_arns["tier1"])) && can(regex(":system/", output.system_arns["shop"]))
    error_message = "AWS must accept the key, the role, the policy, the system and the service."
  }

  assert {
    condition     = length(output.alarm_arns) == 3
    error_message = "The alarms must exist."
  }

  assert {
    condition     = length(output.failure_test_ids) == 4 && alltrue([for id in values(output.failure_test_ids) : startswith(id, "EXT")])
    error_message = "AWS must accept every ready-made failure test."
  }
}
