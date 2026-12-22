# Composition test, plan only, mock provider only (no AWS calls, account 111122223333):
# security/kms -> database/dynamodb <-> compute/lambda. The Lambda role_arn feeds the table's
# writer_role_arns and the table's stream_arn feeds the Lambda event_sources.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

# The Lambda role ARN is unknown at plan. The plan succeeds: the writer_role_arns label and the
# event_sources key are static, so no for_each key of the table module is unknown, and role_arn in /
# stream_arn out forms no cycle. The stream ARN is known here (table override): with an unknown
# stream ARN, compute/lambda cannot plan (its generated inline policy map filters on an unknown
# policy value, so security/iam/role gets unknown for_each keys). That is a compute/lambda finding;
# until it is fixed a stack creates the table first and wires stream_arn in a second apply.
run "plans_with_unknown_role_arn" {
  command = plan

  override_resource {
    target          = module.table.aws_dynamodb_table.this
    override_during = plan
    values = {
      id         = "shop-dev-orders"
      arn        = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"
      stream_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-17T00:00:00.000"
    }
  }

  assert {
    condition     = keys(local.event_sources) == ["orders"] && output.table.name == "shop-dev-orders"
    error_message = "The stream mapping key is static and the table plans."
  }

  assert {
    condition     = keys(output.lambda.event_source_mapping_arns) == ["orders"]
    error_message = "The function gets one mapping on the table's stream, keyed by the static label."
  }
}

# Same composition with the ARNs known at plan (resource overrides), so later runs can use them.
run "arns_known" {
  command = plan

  override_resource {
    target          = module.kms.aws_kms_key.this
    override_during = plan
    values = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    }
  }

  override_resource {
    target          = module.table.aws_dynamodb_table.this
    override_during = plan
    values = {
      id         = "shop-dev-orders"
      arn        = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders"
      stream_arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-17T00:00:00.000"
    }
  }

  override_resource {
    target          = module.lambda.aws_lambda_function.this
    override_during = plan
    values = {
      arn           = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-projector"
      qualified_arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-projector:1"
      version       = "1"
    }
  }

  override_resource {
    target          = module.lambda.module.role.aws_iam_role.this
    override_during = plan
    values = {
      arn       = "arn:aws:iam::111122223333:role/shop-dev-projector-exec"
      unique_id = "AROAEXAMPLEROLEID0001"
    }
  }

  override_resource {
    target          = module.lambda.module.log_group.aws_cloudwatch_log_group.this
    override_during = plan
    values = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/shop-dev-projector"
    }
  }

  assert {
    condition     = output.table.stream_arn == "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders/stream/2026-12-17T00:00:00.000" && local.event_sources.orders.arn == output.table.stream_arn
    error_message = "The table's stream_arn is the function's event source ARN."
  }

  assert {
    condition     = output.lambda.role_arn == "arn:aws:iam::111122223333:role/shop-dev-projector-exec"
    error_message = "The function exports its role ARN."
  }
}

# The table policy is built inside the table module, and a test assertion cannot address a child
# module's resources. This run plans the table module as the root, fed with the composed outputs.
run "table_policy_names_lambda_role" {
  command = plan

  module {
    source = "../../.."
  }

  variables {
    application      = "shop"
    environment      = "dev"
    name             = "orders"
    kms_key_arn      = run.arns_known.kms_key_arn
    key              = { hash = { name = "pk", type = "S" } }
    stream           = { enabled = true }
    writer_role_arns = { projector = run.arns_known.lambda.role_arn }
  }

  assert {
    condition = one([
      for statement in jsondecode(aws_dynamodb_resource_policy.this[0].policy).Statement : statement.Principal.AWS if statement.Sid == "Writers"
    ]) == [run.arns_known.lambda.role_arn]
    error_message = "The table policy statement Writers names the Lambda role_arn."
  }

  assert {
    condition     = length(jsondecode(aws_dynamodb_resource_policy.this[0].policy).Statement) == 1 && aws_dynamodb_table.this.stream_enabled
    error_message = "Only the Writers statement exists, and the stream is on."
  }
}

# The function's event-source role policy names the composed stream ARN.
run "lambda_policy_names_stream" {
  command = plan

  module {
    source = "../../../../../compute/lambda"
  }

  variables {
    application = "shop"
    environment = "dev"
    name        = "projector"
    kms_key_arn = run.arns_known.kms_key_arn
    package = {
      s3_bucket = "shop-artifacts"
      s3_key    = "projector.zip"
      runtime   = "python3.13"
      handler   = "app.handler"
    }
    event_sources = {
      orders = { arn = run.arns_known.table.stream_arn }
    }
  }

  assert {
    condition = one([
      for statement in jsondecode(local.inline_policies["event_sources"]).Statement : statement.Resource if statement.Sid == "Sourceorders"
    ]) == run.arns_known.table.stream_arn
    error_message = "The event-source policy statement Sourceorders names the table's stream ARN."
  }
}
