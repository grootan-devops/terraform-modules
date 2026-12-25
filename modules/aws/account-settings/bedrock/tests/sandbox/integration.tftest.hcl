provider "aws" {}

variables {
  application = "bedrockacct-sbx"
  environment = "dev"
  name        = "test"
}

run "setup" {
  state_key = "setup"

  module {
    source = "./tests/sandbox/setup"
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    service_principals = {
      bedrock = {
        service         = "bedrock.amazonaws.com"
        actions         = ["kms:GenerateDataKey"]
        source_accounts = [run.setup.account_id]
        source_arns     = ["arn:aws:bedrock:${run.setup.region}:${run.setup.account_id}:*"]
      }
    }

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.${run.setup.region}.amazonaws.com"] }
        actions = [
          "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
          "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
        ]
        conditions = [
          { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${run.setup.region}:${run.setup.account_id}:*"] },
        ]
      }
    }
  }
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    kms_key_arn   = run.setup_kms.arn
    force_destroy = true

    policy_statements = {
      BedrockLogs = {
        actions           = ["s3:PutObject"]
        resource_suffixes = ["/AWSLogs/${run.setup.account_id}/BedrockModelInvocationLogs/*", "/large/AWSLogs/${run.setup.account_id}/BedrockModelInvocationLogs/*"]
        principals        = [{ type = "Service", identifiers = ["bedrock.amazonaws.com"] }]
        conditions = [
          { test = "StringEquals", variable = "aws:SourceAccount", values = [run.setup.account_id] },
          { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:bedrock:${run.setup.region}:${run.setup.account_id}:*"] },
        ]
      }
    }
  }
}

run "everything_on" {
  variables {
    kms_key_arn            = run.setup_kms.arn
    manage_token_vault_key = true

    invocation_logs = {
      create            = true
      large_data_bucket = { name = run.setup_bucket.ready.name, prefix = "large" }
      s3_bucket         = { name = run.setup_bucket.ready.name }
    }

    enforced_guardrail = {
      arn             = run.setup.guardrail_arn
      version         = run.setup.guardrail_version
      excluded_models = ["amazon.titan-embed-text-v2:0"]
    }

    alarms = { create = true }
  }

  assert {
    condition     = output.log_group_name == "/aws/bedrock/bedrockacct-sbx-dev-test/model-invocations" && length(output.alarm_arns) == 3
    error_message = "AWS must accept the role, the bucket policy and the query of every alarm."
  }

  assert {
    condition     = aws_bedrock_enforced_guardrail_configuration.this[0].config_id != "" && aws_bedrock_enforced_guardrail_configuration.this[0].owner == "ACCOUNT"
    error_message = "AWS must enforce the guardrail for the account."
  }

  assert {
    condition     = aws_bedrockagentcore_token_vault_cmk.this[0].kms_configuration[0].key_type == "CustomerManagedKey"
    error_message = "AWS must accept the key for the token vault."
  }
}

run "token_vault_back_to_the_aws_key" {
  variables {
    encryption             = "aws_key"
    manage_token_vault_key = true
  }

  assert {
    condition     = aws_bedrockagentcore_token_vault_cmk.this[0].kms_configuration[0].key_type == "ServiceManagedKey" && output.log_group_name == null
    error_message = "The vault must leave the test key before the key is deleted, and the logs must be off."
  }
}
