# Mock-provider test of the sandbox helper: no AWS calls. Account 111122223333.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }
}

variables {
  bucket_name = "sbx-dev-alb-it-logs"
  policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Sid\":\"AllowElbLogDelivery\",\"Effect\":\"Allow\",\"Principal\":{\"Service\":\"logdelivery.elasticloadbalancing.amazonaws.com\"},\"Action\":\"s3:PutObject\",\"Resource\":[\"arn:aws:s3:::sbx-dev-alb-it-logs/alb/AWSLogs/111122223333/*\"]}]}"
}

run "bucket_with_sse_s3_and_policy" {
  command = plan

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.logs.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "The helper bucket must use SSE-S3 (AES256)."
  }

  assert {
    condition     = aws_s3_bucket_policy.logs.policy == var.policy_json && aws_s3_bucket.logs.force_destroy == true
    error_message = "The helper must apply the given policy and allow teardown with objects inside."
  }

  assert {
    condition     = length(data.aws_s3_object.test_file) == 0
    error_message = "The test file is read only with check_test_file = true."
  }
}

run "test_file_location" {
  command = plan

  variables {
    check_test_file = true
  }

  assert {
    condition     = data.aws_s3_object.test_file[0].key == "alb/AWSLogs/111122223333/ELBAccessLogTestFile"
    error_message = "The test file key must be <prefix>/AWSLogs/<account>/ELBAccessLogTestFile."
  }
}
