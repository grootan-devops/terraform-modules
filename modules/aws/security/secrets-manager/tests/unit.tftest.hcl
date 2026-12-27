variables {
  application = "shop"
  environment = "dev"
  name        = "api"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_secretsmanager_secret" {
    defaults = {
      id  = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"
      arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"
    }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_secretsmanager_secret.this.name == "shop-dev-api" && aws_secretsmanager_secret.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_secretsmanager_secret.this.recovery_window_in_days == 7 && aws_secretsmanager_secret.this.description == null && !aws_secretsmanager_secret.this.force_overwrite_replica_secret
    error_message = "The secret must have the rendered name, your key and 7 days to restore it."
  }

  assert {
    condition     = aws_secretsmanager_secret.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-api", ManagedBy = "Terraform" })
    error_message = "The secret must have the governance tags."
  }

  assert {
    condition     = length(aws_secretsmanager_secret_policy.this) == 0 && length(aws_secretsmanager_secret_rotation.this) == 0 && length(aws_lambda_permission.rotation) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_secretsmanager_secret.this.replica) == 0
    error_message = "No policy, so no access for other accounts, and no rotation, alert or replica."
  }

  assert {
    condition     = toset(keys(data.aws_kms_key.this)) == toset(["secret"])
    error_message = "Only the key of the secret is checked."
  }

  assert {
    condition     = output.id == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf" && output.arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf" && length(output.replica_arns) == 0
    error_message = "The outputs must name the secret."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ReadSecret", Effect = "Allow", Action = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"], Resource = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"] }, { Sid = "KeyToRead", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringEquals = { "kms:EncryptionContext:SecretARN" = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"] } } }] }
    error_message = "The reader reads this secret only, and uses the key only for it."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "WriteSecret", Effect = "Allow", Action = ["secretsmanager:DescribeSecret", "secretsmanager:PutSecretValue"], Resource = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"] }, { Sid = "KeyToWrite", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringEquals = { "kms:EncryptionContext:SecretARN" = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"] } } }] }
    error_message = "The writer stores a value, and cannot read it."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                    = null
    secret_name             = null
    description             = null
    encryption              = null
    recovery_window_in_days = null
    reader_arns             = null
    writer_arns             = null
    policy_statements       = null
    replicas                = null
    overwrite_replicas      = null
    rotation                = null
    alerts                  = null
  }

  assert {
    condition     = aws_secretsmanager_secret.this.name == "shop-dev-api" && aws_secretsmanager_secret.this.recovery_window_in_days == 7 && length(aws_secretsmanager_secret_policy.this) == 0 && length(aws_secretsmanager_secret_rotation.this) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_secretsmanager_secret.this.replica) == 0
    error_message = "null must be the same as not set."
  }
}

run "settings" {
  command = apply

  variables {
    secret_name             = "AmazonMSK_shop/kafka+a=b.c@d"
    description             = "Login of Kafka."
    recovery_window_in_days = 14
    overwrite_replicas      = true
    tags                    = { Team = "data", Environment = "wrong" }
  }

  assert {
    condition     = aws_secretsmanager_secret.this.name == "AmazonMSK_shop/kafka+a=b.c@d" && aws_secretsmanager_secret.this.description == "Login of Kafka." && aws_secretsmanager_secret.this.recovery_window_in_days == 14 && aws_secretsmanager_secret.this.force_overwrite_replica_secret
    error_message = "Own name, description, window and overwrite must reach the secret."
  }

  assert {
    condition     = aws_secretsmanager_secret.this.tags["Team"] == "data" && aws_secretsmanager_secret.this.tags["Environment"] == "dev" && aws_secretsmanager_secret.this.tags["Name"] == "shop-dev-api"
    error_message = "The governance tags must win."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    replicas    = { eu-west-1 = {} }
    reader_arns = { app = "arn:aws:iam::111122223333:role/app" }
  }

  assert {
    condition     = aws_secretsmanager_secret.this.kms_key_id == null && length(data.aws_kms_key.this) == 0 && length(aws_secretsmanager_secret_policy.this) == 1
    error_message = "aws_key uses the key of AWS, and a role of the own account can still read."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ReadSecret", Effect = "Allow", Action = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"], Resource = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf", "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-dev-api-AbCdEf"] }] }
    error_message = "Without a key of yours there is no key statement."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "WriteSecret", Effect = "Allow", Action = ["secretsmanager:DescribeSecret", "secretsmanager:PutSecretValue"], Resource = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"] }] }
    error_message = "Without a key of yours there is no key statement."
  }
}

run "access" {
  command   = apply
  state_key = "access"

  variables {
    reader_arns = { app = "arn:aws:iam::111122223333:role/app", again = "arn:aws:iam::111122223333:role/app", billing = "arn:aws:iam::444455556666:role/billing" }
    writer_arns = { admin = "arn:aws:iam::111122223333:user/ops/jane" }
  }

  assert {
    condition     = aws_secretsmanager_secret_policy.this[0].block_public_policy && aws_secretsmanager_secret_policy.this[0].secret_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"
    error_message = "AWS must refuse a public policy."
  }

  assert {
    condition     = jsondecode(aws_secretsmanager_secret_policy.this[0].policy).Statement == [{ Sid = "ReadSecret", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:role/app", "arn:aws:iam::444455556666:role/billing"] }, Action = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"], Resource = "*" }, { Sid = "WriteSecret", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::111122223333:user/ops/jane"] }, Action = ["secretsmanager:DescribeSecret", "secretsmanager:PutSecretValue"], Resource = "*" }]
    error_message = "The policy must name exactly the readers and writers."
  }
}

run "access_off" {
  command   = apply
  state_key = "access"

  assert {
    condition     = length(aws_secretsmanager_secret_policy.this) == 0 && aws_secretsmanager_secret.this.name == "shop-dev-api"
    error_message = "Without readers and writers the policy goes, and the secret stays."
  }
}

run "statements" {
  command = apply

  variables {
    policy_statements = {
      Org = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
        conditions = [
          { test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] },
          { test = "StringEquals", variable = "aws:PrincipalTag/Team", values = ["data"] },
        ]
      }
      Service = {
        actions    = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
        principals = [{ type = "Service", identifiers = ["appflow.amazonaws.com"] }]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
      }
      OnlyVpc = {
        effect     = "Deny"
        actions    = ["secretsmanager:*"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
        conditions = [{ test = "StringNotEquals", variable = "aws:SourceVpce", values = ["vpce-1a2b3c4d"] }]
      }
      Partner = {
        actions    = ["secretsmanager:DescribeSecret"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::444455556666:role/billing"] }]
      }
    }
  }

  assert {
    condition     = { for statement in jsondecode(aws_secretsmanager_secret_policy.this[0].policy).Statement : statement.Sid => jsonencode(statement) } == { Org = jsonencode({ Sid = "Org", Effect = "Allow", Principal = { AWS = ["*"] }, Action = ["secretsmanager:GetSecretValue"], Resource = "*", Condition = { StringEquals = { "aws:PrincipalOrgID" = ["o-a1b2c3d4e5"], "aws:PrincipalTag/Team" = ["data"] } } }), Service = jsonencode({ Sid = "Service", Effect = "Allow", Principal = { Service = ["appflow.amazonaws.com"] }, Action = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"], Resource = "*", Condition = { StringEquals = { "aws:SourceAccount" = ["111122223333"] } } }), OnlyVpc = jsonencode({ Sid = "OnlyVpc", Effect = "Deny", Principal = { AWS = ["*"] }, Action = ["secretsmanager:*"], Resource = "*", Condition = { StringNotEquals = { "aws:SourceVpce" = ["vpce-1a2b3c4d"] } } }), Partner = jsonencode({ Sid = "Partner", Effect = "Allow", Principal = { AWS = ["arn:aws:iam::444455556666:role/billing"] }, Action = ["secretsmanager:DescribeSecret"], Resource = "*" }) }
    error_message = "Each statement must reach the policy unchanged."
  }
}

run "replicas" {
  command   = apply
  state_key = "replicas"

  variables {
    replicas = { eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  assert {
    condition     = [for replica in aws_secretsmanager_secret.this.replica : [replica.region, replica.kms_key_id]] == [["eu-west-1", "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"]]
    error_message = "The copy must be in the Region with its own key."
  }

  assert {
    condition     = data.aws_kms_key.this["eu-west-1"].region == "eu-west-1" && data.aws_kms_key.this["eu-west-1"].key_id == "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "The key of the copy is checked in its own Region."
  }

  assert {
    condition     = output.replica_arns == tomap({ eu-west-1 = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-dev-api-AbCdEf" })
    error_message = "A copy has the same ARN with its own Region."
  }

  assert {
    condition     = jsondecode(output.reader_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ReadSecret", Effect = "Allow", Action = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"], Resource = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf", "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-dev-api-AbCdEf"] }, { Sid = "KeyToRead", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111", "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringEquals = { "kms:EncryptionContext:SecretARN" = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf", "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-dev-api-AbCdEf"] } } }] }
    error_message = "The reader may read the copy too."
  }

  assert {
    condition     = jsondecode(output.writer_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "WriteSecret", Effect = "Allow", Action = ["secretsmanager:DescribeSecret", "secretsmanager:PutSecretValue"], Resource = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"] }, { Sid = "KeyToWrite", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringEquals = { "kms:EncryptionContext:SecretARN" = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"] } } }] }
    error_message = "A copy cannot be written."
  }
}

run "replicas_off" {
  command   = apply
  state_key = "replicas"

  assert {
    condition     = length(aws_secretsmanager_secret.this.replica) == 0 && length(output.replica_arns) == 0 && aws_secretsmanager_secret.this.name == "shop-dev-api"
    error_message = "The copy goes, and the secret stays."
  }
}

run "rotation" {
  command   = apply
  state_key = "rotation"

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", every_days = 30 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_lambda_arn == "arn:aws:lambda:us-east-1:111122223333:function:rotate" && aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].automatically_after_days == 30 && aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].schedule_expression == null && aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].duration == null && !aws_secretsmanager_secret_rotation.this[0].rotate_immediately
    error_message = "The rotation must use the function and the days, and not start at once."
  }

  assert {
    condition     = aws_lambda_permission.rotation[0].function_name == "arn:aws:lambda:us-east-1:111122223333:function:rotate" && aws_lambda_permission.rotation[0].qualifier == null && aws_lambda_permission.rotation[0].principal == "secretsmanager.amazonaws.com" && aws_lambda_permission.rotation[0].source_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf" && aws_lambda_permission.rotation[0].source_account == "111122223333" && aws_lambda_permission.rotation[0].action == "lambda:InvokeFunction" && aws_lambda_permission.rotation[0].statement_id == "shop-dev-api-rotation"
    error_message = "Secrets Manager may call the function only for this secret."
  }
}

run "rotation_schedule" {
  command   = apply
  state_key = "rotation"

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate:live", schedule = "cron(0 2 ? * SUN *)", window_hours = 3, rotate_immediately = true }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_lambda_arn == "arn:aws:lambda:us-east-1:111122223333:function:rotate:live" && aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].schedule_expression == "cron(0 2 ? * SUN *)" && aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].duration == "3h" && aws_secretsmanager_secret_rotation.this[0].rotate_immediately && aws_lambda_permission.rotation[0].function_name == "arn:aws:lambda:us-east-1:111122223333:function:rotate" && aws_lambda_permission.rotation[0].qualifier == "live"
    error_message = "Schedule, window, start and alias must reach AWS."
  }
}

run "rotation_off" {
  command   = apply
  state_key = "rotation"

  assert {
    condition     = length(aws_secretsmanager_secret_rotation.this) == 0 && length(aws_lambda_permission.rotation) == 0 && aws_secretsmanager_secret.this.name == "shop-dev-api"
    error_message = "The rotation goes, and the secret stays."
  }
}

run "schedule_0" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "rate(4 hours)", window_hours = 4 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].schedule_expression == "rate(4 hours)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_1" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "rate(1 day)", window_hours = 24 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].schedule_expression == "rate(1 day)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_2" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "rate(999 days)", window_hours = 1 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].schedule_expression == "rate(999 days)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_3" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 */4 * * ? *)", window_hours = 2 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].schedule_expression == "cron(0 */4 * * ? *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_4" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 8 1,15 1/3 ? *)", window_hours = 1 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].schedule_expression == "cron(0 8 1,15 1/3 ? *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_5" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 17 L * ? *)", window_hours = 1 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].schedule_expression == "cron(0 17 L * ? *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "schedule_6" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 0 ? 1/11 2#1 *)", window_hours = 1 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].schedule_expression == "cron(0 0 ? 1/11 2#1 *)"
    error_message = "A valid schedule must be accepted."
  }
}

run "every_1_days" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", every_days = 1 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].automatically_after_days == 1
    error_message = "The limit must be accepted."
  }
}

run "every_1000_days" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", every_days = 1000 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].automatically_after_days == 1000
    error_message = "The limit must be accepted."
  }
}

run "recovery_0" {
  command = plan

  variables {
    recovery_window_in_days = 0
  }

  assert {
    condition     = aws_secretsmanager_secret.this.recovery_window_in_days == 0
    error_message = "The limit must be accepted."
  }
}

run "recovery_7" {
  command = plan

  variables {
    recovery_window_in_days = 7
  }

  assert {
    condition     = aws_secretsmanager_secret.this.recovery_window_in_days == 7
    error_message = "The limit must be accepted."
  }
}

run "recovery_30" {
  command = plan

  variables {
    recovery_window_in_days = 30
  }

  assert {
    condition     = aws_secretsmanager_secret.this.recovery_window_in_days == 30
    error_message = "The limit must be accepted."
  }
}

run "alerts" {
  command   = apply
  state_key = "alerts"

  variables {
    alerts = {
      problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
      changes  = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["value_changed"], enabled = false }
    }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["problems"].name == "shop-dev-api-secrets-manager-problems" && aws_cloudwatch_event_rule.alert["problems"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["problems"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["problems"].tags["Name"] == "shop-dev-api-secrets-manager-problems"
    error_message = "The rule must have its name and be on."
  }

  assert {
    condition     = jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["problems"].event_pattern)) == jsonencode({ source = ["aws.secretsmanager"], "$or" = [{ "detail-type" = ["AWS API Call via CloudTrail"], detail = { eventName = ["DeleteSecret"], responseElements = { arn = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"] } } }, { "detail-type" = ["AWS API Call via CloudTrail"], detail = { eventName = ["DeleteResourcePolicy", "PutResourcePolicy"], responseElements = { arn = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"] } } }, { "detail-type" = ["AWS Service Event via CloudTrail"], detail = { eventName = ["ReplicationFailed"], additionalEventData = { SecretId = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf", { exists = false }] } } }, { "detail-type" = ["AWS Service Event via CloudTrail"], detail = { eventName = ["RotationAbandoned", "RotationFailed", "TestRotationFailed"], additionalEventData = { SecretId = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"] } } }] })
    error_message = "By default the rule reports all problems of this secret only."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["changes"].state == "DISABLED" && jsonencode(jsondecode(aws_cloudwatch_event_rule.alert["changes"].event_pattern)) == jsonencode({ source = ["aws.secretsmanager"], "detail-type" = ["Secret Label Updated"], resources = ["arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-api-AbCdEf"], detail = { labelUpdated = ["AWSCURRENT"] } })
    error_message = "A single alert can be paused, and can report new values."
  }

  assert {
    condition     = alltrue([for label in ["problems", "changes"] : aws_cloudwatch_event_target.alert[label].arn == "arn:aws:sns:us-east-1:111122223333:alerts" && aws_cloudwatch_event_target.alert[label].rule == "shop-dev-api-secrets-manager-${label}" && aws_cloudwatch_event_target.alert[label].event_bus_name == "default"])
    error_message = "Each rule must send to the topic."
  }
}

run "alerts_off" {
  command   = apply
  state_key = "alerts"

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_cloudwatch_event_target.alert) == 0
    error_message = "No alert is left."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    replicas    = { cn-northwest-1 = { kms_key_arn = "arn:aws-cn:kms:cn-northwest-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
    reader_arns = { app = "arn:aws-cn:iam::111122223333:role/app" }
    rotation    = { lambda_arn = "arn:aws-cn:lambda:cn-north-1:111122223333:function:rotate", every_days = 30 }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_resource {
    target = aws_secretsmanager_secret.this
    values = { id = "arn:aws-cn:secretsmanager:cn-north-1:111122223333:secret:shop-dev-api-AbCdEf", arn = "arn:aws-cn:secretsmanager:cn-north-1:111122223333:secret:shop-dev-api-AbCdEf" }
  }

  assert {
    condition     = output.replica_arns["cn-northwest-1"] == "arn:aws-cn:secretsmanager:cn-northwest-1:111122223333:secret:shop-dev-api-AbCdEf" && jsondecode(aws_secretsmanager_secret_policy.this[0].policy).Statement[0].Principal.AWS == ["arn:aws-cn:iam::111122223333:role/app"]
    error_message = "The module must work in China."
  }
}

run "wrong_application_upper" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_environment_test" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name_end" {
  command = plan

  variables {
    name = "api-"
  }

  expect_failures = [var.name]
}

run "wrong_name_long" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.name]
}

run "wrong_tags_47" {
  command = plan

  variables {
    tags = { for i in range(47) : "k${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_character" {
  command = plan

  variables {
    tags = { "a#b" = "v" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_value" {
  command = plan

  variables {
    tags = { a = join("", [for i in range(257) : "x"]) }
  }

  expect_failures = [var.tags]
}

run "wrong_secret_name_space" {
  command = plan

  variables {
    secret_name = "my secret"
  }

  expect_failures = [var.secret_name]
}

run "wrong_secret_name_long" {
  command = plan

  variables {
    secret_name = join("", [for i in range(513) : "x"])
  }

  expect_failures = [var.secret_name]
}

run "wrong_description_long" {
  command = plan

  variables {
    description = format("%02049d", 0)
  }

  expect_failures = [var.description]
}

run "wrong_encryption_off" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "wrong_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/shop"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_recovery_6" {
  command = plan

  variables {
    recovery_window_in_days = 6
  }

  expect_failures = [var.recovery_window_in_days]
}

run "wrong_recovery_31" {
  command = plan

  variables {
    recovery_window_in_days = 31
  }

  expect_failures = [var.recovery_window_in_days]
}

run "wrong_recovery_half" {
  command = plan

  variables {
    recovery_window_in_days = 7.5
  }

  expect_failures = [var.recovery_window_in_days]
}

run "wrong_reader_everybody" {
  command = plan

  variables {
    reader_arns = { all = "*" }
  }

  expect_failures = [var.reader_arns]
}

run "wrong_reader_null" {
  command = plan

  variables {
    reader_arns = { all = null }
  }

  expect_failures = [var.reader_arns]
}

run "wrong_writer_everybody" {
  command = plan

  variables {
    writer_arns = { all = "*" }
  }

  expect_failures = [var.writer_arns]
}

run "wrong_replica_no_key" {
  command = plan

  variables {
    replicas = { eu-west-1 = {} }
  }

  expect_failures = [var.replicas]
}

run "wrong_replica_key_region" {
  command = plan

  variables {
    replicas = { eu-west-1 = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [var.replicas]
}

run "wrong_replica_region_name" {
  command = plan

  variables {
    replicas = { Ireland = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [var.replicas]
}

run "wrong_replica_null" {
  command = plan

  variables {
    replicas = { eu-west-1 = null }
  }

  expect_failures = [var.replicas]
}

run "wrong_replica_key_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    replicas    = { eu-west-1 = { kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [var.replicas]
}

run "wrong_rotation_lambda" {
  command = plan

  variables {
    rotation = { lambda_arn = "rotate", every_days = 30 }
  }

  expect_failures = [var.rotation]
}

run "wrong_rotation_no_time" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate" }
  }

  expect_failures = [var.rotation]
}

run "wrong_rotation_two_times" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", every_days = 30, schedule = "rate(30 days)" }
  }

  expect_failures = [var.rotation]
}

run "wrong_rotation_0_days" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", every_days = 0 }
  }

  expect_failures = [var.rotation]
}

run "wrong_rotation_1001_days" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", every_days = 1001 }
  }

  expect_failures = [var.rotation]
}

run "wrong_rotation_window_25" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", every_days = 30, window_hours = 25 }
  }

  expect_failures = [var.rotation]
}

run "wrong_rotation_window_too_long" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "rate(4 hours)", window_hours = 5 }
  }

  expect_failures = [var.rotation]
}

run "wrong_alert_label" {
  command = plan

  variables {
    alerts = { Bad = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_null" {
  command = plan

  variables {
    alerts = { bad = null }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_long" {
  command = plan

  variables {
    alerts = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_fifo" {
  command = plan

  variables {
    alerts = { bad = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_event" {
  command = plan

  variables {
    alerts = { bad = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["read"] } }
  }

  expect_failures = [var.alerts]
}

run "wrong_alert_no_event" {
  command = plan

  variables {
    alerts = { bad = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = [] } }
  }

  expect_failures = [var.alerts]
}

run "window_until_midnight" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 20 * * ? *)", window_hours = 4 }
  }

  assert {
    condition     = aws_secretsmanager_secret_rotation.this[0].rotation_rules[0].duration == "4h"
    error_message = "A window that ends at midnight must be accepted."
  }
}

run "wrong_rotation_window_after_midnight" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 22 * * ? *)", window_hours = 4 }
  }

  expect_failures = [var.rotation]
}

run "wrong_schedule_every_2_hours" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 1/2 * * ? *)" }
  }

  expect_failures = [var.rotation]
}

run "wrong_schedule_0" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "rate(3 hours)" }
  }

  expect_failures = [var.rotation]
}

run "wrong_schedule_1" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "rate(1000 days)" }
  }

  expect_failures = [var.rotation]
}

run "wrong_schedule_2" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "rate(1 days)" }
  }

  expect_failures = [var.rotation]
}

run "wrong_schedule_3" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(15 2 * * ? *)" }
  }

  expect_failures = [var.rotation]
}

run "wrong_schedule_4" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 2 * * * *)" }
  }

  expect_failures = [var.rotation]
}

run "wrong_schedule_5" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 */2 * * ? *)" }
  }

  expect_failures = [var.rotation]
}

run "wrong_schedule_6" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 * ? * SUN *)" }
  }

  expect_failures = [var.rotation]
}

run "wrong_schedule_7" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "cron(0 2 * * ? 2027)" }
  }

  expect_failures = [var.rotation]
}

run "wrong_schedule_8" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:111122223333:function:rotate", schedule = "daily" }
  }

  expect_failures = [var.rotation]
}

run "wrong_statement_label" {
  command = plan

  variables {
    policy_statements = {
      Bad-1 = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/app"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_reserved" {
  command = plan

  variables {
    policy_statements = {
      ReadSecret = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/app"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_effect" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        effect     = "Maybe"
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/app"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_action_other" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["s3:GetObject"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/app"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_action_star" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:*"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/app"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_no_action" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = []
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/app"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_no_principal" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = []
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_principal_type" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Federated", identifiers = ["x"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_principal_account" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["111122223333"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_service_name" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["*"] }]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["x"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_no_value" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/app"] }]
        conditions = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = [] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_condition_twice" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["arn:aws:iam::111122223333:role/app"] }]
        conditions = [{ test = "StringEquals", variable = "aws:SourceVpc", values = ["a"] }, { test = "StringEquals", variable = "AWS:sourcevpc", values = ["b"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_public" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_public_other_condition" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
        conditions = [{ test = "StringEquals", variable = "aws:SourceVpc", values = ["x"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_public_not" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
        conditions = [{ test = "StringNotEquals", variable = "aws:PrincipalOrgID", values = ["x"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_public_star" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
        conditions = [{ test = "StringLike", variable = "aws:PrincipalOrgID", values = ["*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_public_if_exists" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
        conditions = [{ test = "StringEqualsIfExists", variable = "aws:PrincipalOrgID", values = ["x"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_deny_everybody" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        effect     = "Deny"
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_service_open" {
  command = plan

  variables {
    policy_statements = {
      Bad = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["appflow.amazonaws.com"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_statement_null" {
  command = plan

  variables {
    policy_statements = { Bad = null }
  }

  expect_failures = [var.policy_statements]
}

run "other_account_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    reader_arns = { billing = "arn:aws:iam::444455556666:role/billing" }
  }

  expect_failures = [aws_secretsmanager_secret_policy.this]
}

run "organization_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    policy_statements = {
      Org = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "AWS", identifiers = ["*"] }]
        conditions = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
      }
    }
  }

  expect_failures = [aws_secretsmanager_secret_policy.this]
}

run "policy_too_long" {
  command = plan

  variables {
    reader_arns = { for i in range(400) : "r${i}" => "arn:aws:iam::111122223333:role/application-with-a-long-name-${i}" }
  }

  expect_failures = [aws_secretsmanager_secret_policy.this]
}

run "replica_in_own_region" {
  command = plan

  variables {
    replicas = { us-east-1 = { kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [aws_secretsmanager_secret.this]
}

run "rotation_other_region" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:eu-west-1:111122223333:function:rotate", every_days = 30 }
  }

  expect_failures = [aws_secretsmanager_secret_rotation.this]
}

run "rotation_other_account" {
  command = plan

  variables {
    rotation = { lambda_arn = "arn:aws:lambda:us-east-1:444455556666:function:rotate", every_days = 30 }
  }

  expect_failures = [aws_secretsmanager_secret_rotation.this]
}

run "key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_aws_managed" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_spec" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "wrong_service_source_account_wildcards" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [{ test = "StringLike", variable = "aws:SourceAccount", values = ["????????????"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_arn_star" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_arn_any_account" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:us-east-1:*:rule/x"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_arn_any_bucket" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3:::*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_organization_wildcards" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [{ test = "StringLike", variable = "aws:SourceOrgID", values = ["o-*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "service_source_account" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_secretsmanager_secret_policy.this[0].policy, "111122223333")
    error_message = "A service that is limited to one source must be accepted."
  }
}

run "service_source_arn" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:us-east-1:111122223333:rule/*"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_secretsmanager_secret_policy.this[0].policy, "arn:aws:events:us-east-1:111122223333:rule/*")
    error_message = "A service that is limited to one source must be accepted."
  }
}

run "service_source_bucket" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3:::shop-prod-uploads"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_secretsmanager_secret_policy.this[0].policy, "arn:aws:s3:::shop-prod-uploads")
    error_message = "A service that is limited to one source must be accepted."
  }
}

run "service_source_organization" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions    = ["secretsmanager:GetSecretValue"]
        principals = [{ type = "Service", identifiers = ["events.amazonaws.com"] }]
        conditions = [{ test = "StringEquals", variable = "aws:SourceOrgID", values = ["o-a1b2c3d4e5"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_secretsmanager_secret_policy.this[0].policy, "o-a1b2c3d4e5")
    error_message = "A service that is limited to one source must be accepted."
  }
}
