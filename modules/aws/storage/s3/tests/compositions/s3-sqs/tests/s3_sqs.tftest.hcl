# Composition test, mock provider only: security/kms feeds storage/s3, integration/sqs and
# integration/dlq; the bucket notifies the queue and the queue names the bucket as an S3 producer.
# Every run uses command = apply, so module outputs are known when asserted.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_resource "aws_kms_key" {
    defaults = {
      arn    = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_id = "1234abcd-12ab-34cd-86ef-1234567890ab"
    }
  }

  mock_resource "aws_kms_alias" {
    defaults = {
      arn = "arn:aws:kms:us-east-1:111122223333:alias/shop-dev-uploads"
    }
  }

  # The inline key check in the three service modules reads the composed key.
  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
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

# The bucket name hash is md5("111122223333-us-east-1"), the same as in the s3 unit tests.
override_resource {
  target = module.s3.aws_s3_bucket.this
  values = {
    id                          = "shop-dev-uploads-553c8dad"
    arn                         = "arn:aws:s3:::shop-dev-uploads-553c8dad"
    bucket_regional_domain_name = "shop-dev-uploads-553c8dad.s3.us-east-1.amazonaws.com"
  }
}

# Distinct queue ARNs in one account and Region, so the redrive, redrive-allow and notification
# Region preconditions see real values.
override_resource {
  target = module.sqs.aws_sqs_queue.this
  values = {
    arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads"
    id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-uploads"
    url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-uploads"
  }
}

override_resource {
  target = module.dlq.aws_sqs_queue.this
  values = {
    arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads-dlq"
    id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-uploads-dlq"
    url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-uploads-dlq"
  }
}

run "no_cycle_and_wiring" {
  command = apply

  # The apply itself proves the graph has no cycle: the queue policy waits for the bucket ARN and
  # the bucket notification waits for the queue ARN.
  assert {
    condition     = output.bucket_arn == "arn:aws:s3:::shop-dev-uploads-553c8dad"
    error_message = "The queue module must receive the bucket's ARN as its S3 producer."
  }

  assert {
    condition     = output.queue_arn == "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads"
    error_message = "The bucket module must receive the queue's ARN as its notification target."
  }
}

run "shared_key" {
  command = apply

  assert {
    condition     = output.bucket_kms_key_arn == output.kms_key_arn
    error_message = "The bucket must be encrypted with the composed key."
  }

  assert {
    condition     = output.queue_kms_key_arn == output.kms_key_arn
    error_message = "The queue must be encrypted with the composed key."
  }
}

# A test assertion cannot read a resource inside a child module, so the two runs below plan each
# module on its own with the ARNs the composition produced, and assert the policy and notification
# those modules render for them.
run "queue_policy_names_bucket" {
  command = apply

  module {
    source = "../../../../../integration/sqs"
  }

  override_resource {
    target = aws_sqs_queue.this
    values = {
      arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads"
      id  = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-uploads"
      url = "https://sqs.us-east-1.amazonaws.com/111122223333/shop-dev-uploads"
    }
  }

  variables {
    application           = "shop"
    environment           = "dev"
    name                  = "uploads"
    kms_key_arn           = run.no_cycle_and_wiring.kms_key_arn
    dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads-dlq"
    producers = {
      uploads = run.no_cycle_and_wiring.bucket_arn
    }
  }

  assert {
    condition = one([
      for statement in jsondecode(aws_sqs_queue_policy.this.policy).Statement : statement
      if statement.Sid == "Produceruploads"
      ]) == {
      Sid       = "Produceruploads"
      Effect    = "Allow"
      Principal = { Service = "s3.amazonaws.com" }
      Action    = ["sqs:SendMessage"]
      Resource  = "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads"
      Condition = {
        ArnLike      = { "aws:SourceArn" = "arn:aws:s3:::shop-dev-uploads-553c8dad" }
        StringEquals = { "aws:SourceAccount" = "111122223333" }
      }
    }
    error_message = "The queue policy must let s3.amazonaws.com send only for the composed bucket ARN and account."
  }
}

run "bucket_notifies_queue" {
  command = apply

  module {
    source = "../../.."
  }

  override_resource {
    target = aws_s3_bucket.this
    values = {
      id  = "shop-dev-uploads-553c8dad"
      arn = "arn:aws:s3:::shop-dev-uploads-553c8dad"
    }
  }

  variables {
    application = "shop"
    environment = "dev"
    name        = "uploads"
    kms_key_arn = run.no_cycle_and_wiring.kms_key_arn
    notifications = {
      create = true
      queues = {
        uploads = {
          arn    = run.no_cycle_and_wiring.queue_arn
          events = ["s3:ObjectCreated:*"]
        }
      }
    }
  }

  assert {
    condition     = one(aws_s3_bucket_notification.this["this"].queue).queue_arn == "arn:aws:sqs:us-east-1:111122223333:shop-dev-uploads"
    error_message = "The bucket notification must target the composed queue ARN."
  }
}
