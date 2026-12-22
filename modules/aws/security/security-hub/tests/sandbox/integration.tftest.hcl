# Sandbox integration test. Applies to a real AWS account and Region (the aggregation Region).
# Run only in a sandbox account: terraform test -test-directory=tests/sandbox
# Set sandbox_kms_key_arn (a customer managed SYMMETRIC_DEFAULT key from security/kms in the same
# account) and sandbox_service_now_secret_arn with -var before running.
#
# Open checks this test answers:
# - Account enablement and aggregator creation (spec section 10).
# - Jira connector reaches PENDING_AUTHORIZATION and returns an auth_url (risk 2).
# - Connector key policy statements from the README are sufficient (AWS-documented for Jira and
#   ServiceNow; the Azure connector's key use is an assumption this test does not cover).
# - ServiceNow connector can read the secret without a resource policy (OQ-7).
# - Feature enablement after account enablement (OQ-4).

provider "aws" {}

variables {
  application                    = "sbx"
  environment                    = "dev"
  name                           = "shub"
  sandbox_kms_key_arn            = "REPLACE_WITH_KEY_ARN"
  sandbox_service_now_secret_arn = "REPLACE_WITH_SECRET_ARN"
}

run "account_and_aggregator" {
  command = apply

  variables {
    account     = { create = true }
    aggregator  = { create = true }
    features    = { NETWORK_SCANNING = { feature_status = "ENABLED" } }
    kms_key_arn = var.sandbox_kms_key_arn
  }

  assert {
    condition     = output.arn != null && output.aggregator_arn != null
    error_message = "Security Hub V2 and the aggregator must be created."
  }

  assert {
    condition     = output.feature_statuses["NETWORK_SCANNING"] == "ENABLED"
    error_message = "NETWORK_SCANNING must be enabled after the account is enabled (OQ-4)."
  }
}

run "jira_connector_pending_authorization" {
  command = apply

  variables {
    account     = { create = true }
    aggregator  = { create = true }
    kms_key_arn = var.sandbox_kms_key_arn
    connectors = {
      sbx-jira = { connector_provider = { jira_cloud = { project_key = "SBX" } } }
    }
  }

  assert {
    condition     = output.connector_health["sbx-jira"] == "PENDING_AUTHORIZATION"
    error_message = "A new Jira connector waits for the OAuth flow."
  }

  assert {
    condition     = nonsensitive(output.connector_auth_urls["sbx-jira"]) != null
    error_message = "A Jira connector returns an auth_url."
  }

  assert {
    condition     = output.kms_key_arn != null
    error_message = "The connector key is read back. The connector applies only if the key policy statements in the README are sufficient."
  }
}

run "service_now_connector_secret_access" {
  command = apply

  variables {
    account     = { create = true }
    aggregator  = { create = true }
    kms_key_arn = var.sandbox_kms_key_arn
    connectors = {
      sbx-snow = {
        connector_provider = {
          service_now = {
            instance_name = "sbx-instance"
            secret_arn    = var.sandbox_service_now_secret_arn
          }
        }
      }
    }
  }

  assert {
    condition     = output.connector_health["sbx-snow"] != null
    error_message = "The ServiceNow connector reports a health status (OQ-7 secret access)."
  }
}
