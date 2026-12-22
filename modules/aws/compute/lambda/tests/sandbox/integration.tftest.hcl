# Sandbox integration test. Creates real resources (functions, a VPC security group, event source
# mappings) in a sandbox account. Run only there, on a schedule or label, never in CI by default:
#
#   terraform test -test-directory=tests/sandbox \
#     -var 'sandbox_region=<region>' \
#     -var 'sandbox_kms_key_arn=<key ARN>' \
#     -var 'sandbox_artifact_bucket=<bucket>' \
#     -var 'sandbox_python_key=<python3.13 zip key, handler app.handler>' \
#     -var 'sandbox_java_key=<java21 zip key, handler shop.Handler::handleRequest>' \
#     -var 'sandbox_java_image_uri=<ECR image in sandbox_region built on a java21 Lambda base image>' \
#     -var 'sandbox_queue_arn=<standard queue ARN>' \
#     -var 'sandbox_stream_arn=<DynamoDB stream ARN of a CMK-encrypted table>' \
#     -var 'sandbox_dlq_arn=<standard failure queue ARN>' \
#     -var 'sandbox_topic_arn=<standard SNS topic ARN>' \
#     -var 'sandbox_vpc_id=<vpc ID>' \
#     -var 'sandbox_subnet_ids=["<subnet in AZ a>","<subnet in AZ b>"]' \
#     -var 'sandbox_default_security_group_id=<the VPC default group>' \
#     -var 'sandbox_capacity_provider_arn=<capacity provider ARN>'
#
# A plain `terraform test` reads only tests/*.tftest.hcl and never runs this file.
#
# The key is created beforehand with security/kms in sandbox_region with the module README
# statements K1 to K5 for the function sbx-dev-itest. The failure queue's policy names the role
# sbx-dev-itest-exec as a producer (integration/dlq producers), after the first run created it
# (IAM eventual consistency: re-run once if the first apply fails with an invalid principal).
#
# Facts this file checks, from the spec's open questions and risks:
#   S1  apply, then a plan with no change to the function (policy JSON and tags round trip).
#   S2  OQ-23 log delivery to the pre-created encrypted group without logs:CreateLogGroup. Manual:
#       aws lambda invoke --function-name sbx-dev-itest:live out.json, then read a stream in
#       /aws/lambda/sbx-dev-itest. No group named differently may appear.
#   S3  OQ-14 trust conditions. Manual: add aws:SourceAccount, then aws:SourceArn, to the role
#       trust policy and invoke again; record whether Lambda still assumes the role.
#   S4  OQ-4 a queue mapping with no filter and kms_key_arn set; CloudTrail shows whether Lambda
#       calls KMS for the mapping.
#   S5  OQ-5 a DynamoDB stream mapping; then remove dynamodb:ListStreams and the key statement by
#       hand and check the mapping still reads.
#   S6  OQ-3, OQ-18 durable execution, SnapStart (Zip and container image) and a capacity
#       provider, one run each.
#   S7  R3 replacing the execution role replaces the function.
#   S8  R6 a VPC function with replacement_security_group_ids destroys without a dependency error
#       on the security group (checked at teardown).
#   S9  an invokers entry creates an alias-scoped permission. Manual: aws sns publish to the topic
#       and see an invocation of the alias.
#   S10 destination delivery and recursion drop. Manual: invoke asynchronously with a payload the
#       handler rejects; a record arrives in the failure queue; DestinationDeliveryFailures stays 0.

provider "aws" {
  region = var.sandbox_region
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "itest"
  kms_key_arn = var.sandbox_kms_key_arn
  package = {
    s3_bucket = var.sandbox_artifact_bucket
    s3_key    = var.sandbox_python_key
    runtime   = "python3.13"
    handler   = "app.handler"
  }
}

run "s1_apply_minimal" {
  assert {
    condition     = output.name == "sbx-dev-itest" && output.version == "1" && output.alias_arn != null
    error_message = "The function, its first published version and the alias live are created."
  }

  assert {
    condition     = output.log_group_name == "/aws/lambda/sbx-dev-itest" && aws_lambda_function.this.logging_config[0].log_group == output.log_group_name
    error_message = "The function logs to the pre-created, encrypted log group."
  }

  assert {
    condition     = aws_lambda_function_recursion_config.this.recursive_loop == "Terminate"
    error_message = "Recursion detection reads back as Terminate."
  }
}

# A pending change to the function would leave version unknown in this plan and fail the check.
run "s1_replan_is_stable" {
  command = plan

  assert {
    condition     = aws_lambda_function.this.version == "1"
    error_message = "A second plan changes nothing on the function."
  }
}

run "s4_s9_s10_sources_destinations_invokers" {
  variables {
    event_sources = {
      orders = { arn = var.sandbox_queue_arn, report_batch_item_failures = true }
    }
    failure_destination = { arn = var.sandbox_dlq_arn }
    invokers = {
      topic = { principal = "sns.amazonaws.com", source_arn = var.sandbox_topic_arn }
    }
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["orders"].kms_key_arn == output.kms_key_arn && contains(["Enabled", "Enabling", "Creating"], aws_lambda_event_source_mapping.this["orders"].state)
    error_message = "S4: the queue mapping is created with the key and no filter."
  }

  assert {
    condition     = aws_lambda_permission.invoker["topic"].qualifier == "live"
    error_message = "S9: the invoke permission is scoped to the alias."
  }

  assert {
    condition     = aws_lambda_function_event_invoke_config.this["alias"].destination_config[0].on_failure[0].destination == var.sandbox_dlq_arn
    error_message = "S10: the alias sends failed async invocations to the failure queue."
  }
}

run "s5_dynamodb_stream" {
  variables {
    event_sources = {
      stream = { arn = var.sandbox_stream_arn }
    }
    failure_destination = { arn = var.sandbox_dlq_arn }
  }

  assert {
    condition     = aws_lambda_event_source_mapping.this["stream"].starting_position == "TRIM_HORIZON" && aws_lambda_event_source_mapping.this["stream"].maximum_retry_attempts == 5
    error_message = "S5: the stream mapping is created with the module's finite retry defaults."
  }
}

run "s6_durable" {
  variables {
    function = { durable = { execution_timeout = 3600 } }
  }

  assert {
    condition     = aws_lambda_function.this.durable_config[0].kms_key_arn == output.kms_key_arn
    error_message = "S6: durable execution state uses the caller's key."
  }
}

run "s6_snap_start" {
  variables {
    package = {
      s3_bucket = var.sandbox_artifact_bucket
      s3_key    = var.sandbox_java_key
      runtime   = "java21"
      handler   = "shop.Handler::handleRequest"
    }
    function = { snap_start = true, memory_size = 1024 }
  }

  assert {
    condition     = aws_lambda_function.this.snap_start[0].apply_on == "PublishedVersions"
    error_message = "S6: SnapStart applies to published versions."
  }
}

run "s6_snap_start_image" {
  variables {
    package  = { image_uri = var.sandbox_java_image_uri }
    function = { snap_start = true, memory_size = 1024 }
  }

  assert {
    condition     = aws_lambda_function.this.package_type == "Image" && aws_lambda_function.this.snap_start[0].apply_on == "PublishedVersions"
    error_message = "S6: SnapStart applies to published versions of a container image function."
  }
}

run "s6_capacity_provider" {
  variables {
    function = { memory_size = 2048 }
    capacity_provider = {
      arn     = var.sandbox_capacity_provider_arn
      scaling = { min_execution_environments = 1, max_execution_environments = 2 }
    }
  }

  assert {
    condition     = aws_lambda_function.this.publish_to == "LATEST_PUBLISHED" && aws_lambda_function_scaling_config.this[0].qualifier == "$LATEST.PUBLISHED"
    error_message = "S6: the function runs on the capacity provider with a scaling config."
  }
}

# Earlier runs published later versions; a replaced function starts again at version 1.
run "s7_role_recreation_replaces_function" {
  plan_options {
    replace = [module.role.aws_iam_role.this]
  }

  assert {
    condition     = output.version == "1" && terraform_data.role_identity.input != null
    error_message = "S7: re-creating the execution role replaces the function (Lambda renews its KMS grant)."
  }
}

run "s8_vpc_with_replacement_group" {
  variables {
    network = {
      vpc_id                         = var.sandbox_vpc_id
      subnet_ids                     = var.sandbox_subnet_ids
      replacement_security_group_ids = [var.sandbox_default_security_group_id]
    }
  }

  assert {
    condition     = aws_lambda_function.this.replace_security_groups_on_destroy && length(aws_security_group.this[0].ingress) == 0 && length(aws_security_group.this[0].egress) == 0
    error_message = "S8: the module's group has no rules and the function swaps groups before destroy."
  }
}
