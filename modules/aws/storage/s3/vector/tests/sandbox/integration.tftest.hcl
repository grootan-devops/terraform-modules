provider "aws" {}

variables {
  application   = "s3v-sbx"
  environment   = "dev"
  name          = "vectors"
  force_destroy = true
}

run "aws_key" {
  state_key = "aws-key"

  variables {
    name       = "plain"
    encryption = "aws_key"

    indexes = {
      documents = {
        dimension       = 4
        distance_metric = "cosine"
        for_bedrock     = true
      }
    }
  }

  assert {
    condition     = output.index_arns["documents"] == "${output.arn}/index/documents"
    error_message = "AWS must create the bucket and the index, with the ARN format that the policies use."
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    deletion_window_in_days = 7

    key_policy_statements = {
      s3vectors-indexing = {
        principals = { Service = ["indexing.s3vectors.amazonaws.com"] }
        actions    = ["kms:Decrypt"]
        conditions = [
          { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3vectors:${split(":", run.aws_key.arn)[3]}:${split(":", run.aws_key.arn)[4]}:bucket/*"] },
          { test = "StringEquals", variable = "aws:SourceAccount", values = [split(":", run.aws_key.arn)[4]] },
          { test = "ForAnyValue:StringEquals", variable = "kms:EncryptionContextKeys", values = ["aws:s3vectors:arn", "aws:s3vectors:resource-id"] },
        ]
      }
    }
  }
}

run "customer_key" {
  variables {
    kms_key_arn = run.setup_kms.arn

    indexes = {
      documents = {
        dimension       = 1024
        distance_metric = "cosine"
        for_bedrock     = true
      }
    }

    policy_statements = {
      OwnAccount = {
        principals = ["arn:aws:iam::${split(":", run.aws_key.arn)[4]}:root"]
        actions    = ["s3vectors:GetIndex", "s3vectors:QueryVectors", "s3vectors:GetVectors"]
        indexes    = ["documents"]
      }
    }
  }

  assert {
    condition     = output.arn != "" && aws_s3vectors_index.this["documents"].index_arn != "" && length(jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement) == 2
    error_message = "AWS must accept the key, the index and the bucket policy."
  }
}

run "update_in_place" {
  variables {
    kms_key_arn = run.setup_kms.arn
    tags        = { Team = "sandbox" }

    indexes = {
      documents = {
        dimension       = 1024
        distance_metric = "cosine"
        for_bedrock     = true
      }
      products = {
        dimension                    = 4
        distance_metric              = "euclidean"
        non_filterable_metadata_keys = ["description"]
        encryption                   = "aws_key"
      }
      plain = {
        dimension       = 4
        distance_metric = "cosine"
      }
    }
  }

  assert {
    condition     = output.index_arns["products"] != "" && output.index_arns["plain"] != ""
    error_message = "AWS must accept new tags and two more indexes."
  }

  assert {
    condition     = length(aws_s3vectors_index.this["documents"].metadata_configuration[0].non_filterable_metadata_keys) == 2 && aws_s3vectors_index.this["products"].encryption_configuration[0].sse_type == "AES256"
    error_message = "AWS must keep the metadata keys and the encryption of each index."
  }
}

run "second_plan" {
  command = plan

  variables {
    kms_key_arn = run.setup_kms.arn
    tags        = { Team = "sandbox" }

    indexes = {
      documents = {
        dimension       = 1024
        distance_metric = "cosine"
        for_bedrock     = true
      }
      products = {
        dimension                    = 4
        distance_metric              = "euclidean"
        non_filterable_metadata_keys = ["description"]
        encryption                   = "aws_key"
      }
      plain = {
        dimension       = 4
        distance_metric = "cosine"
      }
    }
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.creation_time != "" && alltrue([for index in aws_s3vectors_index.this : index.creation_time != ""])
    error_message = "A plan with no change must not replace the bucket or an index. A replaced one has no creation time yet."
  }
}
