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

    alarms = { create = true, thresholds = { requests = 100000 } }
  }

  assert {
    condition     = length(output.alarm_arns) == 1
    error_message = "AWS must accept the query of the alarm."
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

run "aws_services" {
  variables {
    aws_services = {
      defaults = { services = ["s3", "events", "delivery.logs", "logs"] }
      limited = {
        services   = ["cloudwatch.amazonaws.com"]
        actions    = ["kms:Decrypt", "kms:GenerateDataKey*"]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.setup_role.arn)[4]] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_kms_key_policy.this.policy, "AwsService-defaults") && aws_kms_key_policy.this.id == output.id
    error_message = "AWS must accept short names, the principal of CloudWatch Logs in this Region and an entry without conditions."
  }
}

run "aws_services_wildcards" {
  variables {
    aws_services = {
      any-action   = { services = ["sns"], actions = ["*"] }
      any-kms      = { services = ["sns"], actions = ["kms:*", "kms:Generate*"] }
      any-resource = { services = ["sns"], resources = ["arn:${split(":", run.setup_role.arn)[1]}:kms:*:${split(":", run.setup_role.arn)[4]}:key/*"] }
    }
  }

  assert {
    condition     = strcontains(aws_kms_key_policy.this.policy, "AwsService-any-resource") && aws_kms_key_policy.this.id == output.id
    error_message = "AWS must accept * as an action and an ARN as a resource."
  }
}

run "replica" {
  state_key = "multi_region"

  variables {
    name         = "global"
    multi_region = true
    aws_services = { logs = { services = ["logs"] } }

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
