mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333", arn = "arn:aws:iam::111122223333:role/test", id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }

  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  mock_resource "aws_sqs_queue" {
    defaults = { arn = "arn:aws:sqs:us-east-1:111122223333:bus-sbx", url = "https://sqs.us-east-1.amazonaws.com/111122223333/bus-sbx" }
  }
}

run "helper" {
  command = apply

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && output.account_id == "111122223333"
    error_message = "The helper returns the key and the account."
  }

  assert {
    condition     = jsondecode(aws_sqs_queue_policy.failed.policy).Statement[0].Condition.StringEquals["aws:SourceAccount"] == "111122223333" && output.failed_queue_arn == "arn:aws:sqs:us-east-1:111122223333:bus-sbx" && output.queue_arn == output.failed_queue_arn && output.queue_url == "https://sqs.us-east-1.amazonaws.com/111122223333/bus-sbx"
    error_message = "Only EventBridge of this account may send to the queue for failed events."
  }
}
