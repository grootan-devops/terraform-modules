# Sandbox integration tests for security/kms. They create real AWS resources and cost money.
# Run only in a sandbox account, from the module root:
#   terraform test -test-directory=tests/sandbox
# The calling shell supplies credentials and the Region (AWS_REGION, any Region except us-west-2).
# A plain `terraform test` never reads this directory.
#
# KMS cannot delete a key at once: every key made here stays in "pending deletion" for 7 days.

provider "aws" {}

variables {
  application             = "kms-sbx"
  environment             = "dev"
  name                    = "data"
  deletion_window_in_days = 7
}

run "setup_role" {
  state_key = "role"

  module {
    source = "../iam/role"
  }

  variables {
    name             = "user"
    trusted_services = ["ecs-tasks.amazonaws.com"]
  }
}

# AWS accepts the rendered key policy (presets, service and custom statements) and a constrained grant.
run "policy_and_grant" {
  variables {
    key_user_arns = { user = run.setup_role.arn }

    service_principals = {
      sns = {
        service         = "sns.amazonaws.com"
        actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
        source_accounts = [split(":", run.setup_role.arn)[4]]
      }
    }

    key_policy_statements = {
      deny-lockout-bypass = {
        effect     = "Deny"
        principals = { AWS = ["*"] }
        actions    = ["kms:PutKeyPolicy"]
        conditions = [{ test = "Bool", variable = "kms:BypassPolicyLockoutSafetyCheck", values = ["true"] }]
      }
    }

    grants = {
      worker = {
        grantee_principal = run.setup_role.arn
        operations        = ["Encrypt", "Decrypt", "GenerateDataKey"]
        constraints       = { encryption_context_equals = { Department = "Finance" } }
      }
    }
  }

  assert {
    condition     = strcontains(output.arn, ":key/${output.id}") && output.alias == "alias/kms-sbx-dev-data"
    error_message = "id, arn and alias must describe the created key."
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation && aws_kms_grant.this["worker"].grant_id != ""
    error_message = "Rotation must be on and the grant must exist."
  }
}

# A replica in us-west-2 through the region argument, with no second provider.
run "replica" {
  state_key = "multi_region"

  variables {
    name         = "global"
    multi_region = true

    replicas = {
      west = {
        region                  = "us-west-2"
        deletion_window_in_days = 7
      }
    }
  }

  assert {
    condition     = aws_kms_replica_key.this["west"].key_id == output.id && strcontains(aws_kms_replica_key.this["west"].arn, ":us-west-2:")
    error_message = "The replica must share the primary's key ID and sit in us-west-2."
  }
}
