variable "sandbox_regions" {
  type = list(string)
}

variable "sandbox_zone_id" {
  type = string
}

provider "aws" {}

variables {
  application = "arc-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_approver" {
  state_key = "approver"

  module {
    source = "../../security/iam/role"
  }

  variables {
    trusted_services = ["lambda.amazonaws.com"]
  }
}

run "region_switch_plan" {
  variables {
    region_switch_plans = {
      app = {
        regions        = var.sandbox_regions
        primary_region = var.sandbox_regions[0]
        quota_checks   = "warn"

        workflows = {
          failover = {
            action = "activate"
            steps = [
              { name = "ask", approval = { role_arn = run.setup_approver.arn } },
              { name = "dns", health_check = { zone_id = var.sandbox_zone_id, record_name = "arc-sbx.example.com" } },
            ]
          }
        }
      }
    }
  }

  assert {
    condition     = can(regex(":plan/arc-sbx-dev-test-app:", output.region_switch_plan_arns["app"])) && can(regex(":role/arc-sbx-dev-test-arc-app$", output.role_arns["app"]))
    error_message = "AWS must accept the plan and its role."
  }
}

run "health_checks_after_a_second_apply" {
  variables {
    region_switch_plans = {
      app = {
        regions        = var.sandbox_regions
        primary_region = var.sandbox_regions[0]
        quota_checks   = "warn"

        workflows = {
          failover = {
            action = "activate"
            steps = [
              { name = "ask", approval = { role_arn = run.setup_approver.arn } },
              { name = "dns", health_check = { zone_id = var.sandbox_zone_id, record_name = "arc-sbx.example.com" } },
            ]
          }
        }
      }
    }
  }

  assert {
    condition     = length(output.health_check_ids["app"]) == 2
    error_message = "AWS must have made one health check for each Region. If this fails, wait some minutes and run it again."
  }
}
