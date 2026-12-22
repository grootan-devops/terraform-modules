# Sandbox integration test. It creates real resources: run it only in a sandbox account with
#   terraform test -test-directory=tests/sandbox \
#     -var kms_key_arn=<key arn> -var sandbox_role_arn=<role arn>
# The key (security/kms, with the KP1 to KP3 statements from the README) and the role must already
# exist in the same account and Region. A plain `terraform test` never reads this directory.
#
# Not covered here, to be checked by hand in the sandbox: PutVectors and QueryVectors as the reader
# and writer role, index creation failing without KP1 or KP3, a non-TLS request being denied, a
# multi-Region (mrk-) key, replacement of the bucket on a key change, and a role in another account.

variable "sandbox_role_arn" {
  description = "Existing IAM role in the sandbox account, used as both a reader and a writer."
  type        = string
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "s3vectors-it"

  vector_bucket = {
    force_destroy = true
  }

  indexes = {
    docs = {
      dimension                    = 4
      distance_metric              = "cosine"
      non_filterable_metadata_keys = ["source_text"]
    }
  }
}

run "bucket_and_index" {
  command = apply

  variables {
    readers = {
      app = var.sandbox_role_arn
    }
    writers = {
      app = var.sandbox_role_arn
    }
  }

  assert {
    condition     = aws_s3vectors_vector_bucket.this.encryption_configuration[0].sse_type == "aws:kms" && aws_s3vectors_vector_bucket.this.encryption_configuration[0].kms_key_arn == data.aws_kms_key.this.arn
    error_message = "AWS must store aws:kms with the caller's key on the vector bucket."
  }

  assert {
    condition     = aws_s3vectors_index.this["docs"].encryption_configuration[0].sse_type == "aws:kms" && aws_s3vectors_index.this["docs"].encryption_configuration[0].kms_key_arn == data.aws_kms_key.this.arn
    error_message = "AWS must store aws:kms with the caller's key on the index, not AES256."
  }

  assert {
    condition     = output.arn == local.vector_bucket_arn && output.index_arns["docs"] == local.index_arns["docs"]
    error_message = "The ARNs the module builds for its policies must equal the ARNs AWS returns."
  }

  assert {
    condition     = contains([for statement in jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement : statement.Sid], "DenyInsecureTransport")
    error_message = "AWS must accept and store the TLS-only deny in the vector bucket policy."
  }

  assert {
    condition     = contains([for statement in jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement : statement.Sid], "ReaderRoles") && contains([for statement in jsondecode(aws_s3vectors_vector_bucket_policy.this.policy).Statement : statement.Sid], "WriterRoles")
    error_message = "The ReaderRoles and WriterRoles statements must be in the stored bucket policy."
  }
}
