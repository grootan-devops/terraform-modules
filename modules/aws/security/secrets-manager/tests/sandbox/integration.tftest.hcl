provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "copy"
  region = "us-west-2"
}

variables {
  application             = "sm-sbx"
  environment             = "dev"
  name                    = "main"
  recovery_window_in_days = 0
}

run "aws_key" {
  state_key = "aws-key"

  variables {
    name       = "plain"
    encryption = "aws_key"
  }

  assert {
    condition     = startswith(split(":", output.arn)[6], "sm-sbx-dev-plain-")
    error_message = "AWS must create a secret without a value, with its own key."
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../kms"
  }

  variables {
    name                    = "secrets"
    deletion_window_in_days = 7
  }
}

run "setup_kms_copy" {
  state_key = "kms-copy"

  providers = {
    aws = aws.copy
  }

  module {
    source = "../kms"
  }

  variables {
    name                    = "secrets"
    deletion_window_in_days = 7
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    name        = "alerts"
    kms_key_arn = run.setup_kms.arn
  }
}

run "customer_key" {
  variables {
    kms_key_arn = run.setup_kms.arn
    reader_arns = { own = "arn:aws:iam::${split(":", run.setup_kms.arn)[4]}:root" }
    writer_arns = { own = "arn:aws:iam::${split(":", run.setup_kms.arn)[4]}:root" }
    replicas    = { us-west-2 = { kms_key_arn = run.setup_kms_copy.arn } }

    policy_statements = {
      OnlyAccountDeletes = {
        effect     = "Deny"
        actions    = ["secretsmanager:DeleteSecret"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
        conditions = [{ test = "StringNotEquals", variable = "aws:PrincipalAccount", values = [split(":", run.setup_kms.arn)[4]] }]
      }
    }

    alerts = {
      all = {
        sns_topic_arn = run.setup_topic.arn
        events        = ["deleted", "policy_changed", "replication_failed", "rotation_failed", "value_changed"]
      }
    }
  }

  assert {
    condition     = length(aws_secretsmanager_secret.this.replica) == 1 && startswith(output.replica_arns["us-west-2"], "arn:")
    error_message = "AWS must create the copy with its own key."
  }

  assert {
    condition     = length(jsondecode(aws_secretsmanager_secret_policy.this[0].policy).Statement) == 3 && startswith(aws_cloudwatch_event_rule.alert["all"].arn, "arn:")
    error_message = "AWS must accept the policy and the event pattern."
  }
}

run "setup_function" {
  state_key = "function"

  module {
    source = "./tests/sandbox/rotation-function"
  }

  variables {
    secret_arn = run.customer_key.arn
  }
}

run "rotation" {
  variables {
    kms_key_arn = run.setup_kms.arn

    rotation = {
      lambda_arn   = run.setup_function.arn
      schedule     = "cron(0 2 ? * SUN *)"
      window_hours = 3
    }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_enabled && output.arn == run.customer_key.arn && length(aws_secretsmanager_secret.this.replica) == 0
    error_message = "AWS must accept the rotation, and the secret must stay when the copy, policy and alert go."
  }
}

run "no_change" {
  command = plan

  variables {
    kms_key_arn = run.setup_kms.arn

    rotation = {
      lambda_arn   = run.setup_function.arn
      schedule     = "cron(0 2 ? * SUN *)"
      window_hours = 3
    }
  }

  assert {
    condition     = output.arn == run.customer_key.arn
    error_message = "A second plan must keep the secret."
  }
}
