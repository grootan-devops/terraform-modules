# Sandbox integration test. It creates real resources: run it only in a sandbox account with
#   terraform test -test-directory=tests/sandbox \
#     -var kms_key_arn=<key arn> -var bucket_arn=<bucket arn> \
#     -var subnet_id=<subnet id> -var security_group_id=<sg id> -var client_role_arn=<role arn>
# The key (security/kms, with the README key policy statements), the bucket (storage/s3, versioning
# on), the subnet, the security group (inbound TCP 2049 from the client) and the client role must
# already exist in the same account and Region. A plain `terraform test` never reads this directory.
#
# Not covered here, to be checked by hand in the sandbox (README "Sandbox-pending decisions"): mounting
# from EC2 directly and through an access point, an empty second plan (kms_key_id read-back format),
# the KP1 key policy principal and conditions, whether clients need kms:Decrypt on an SSE-KMS bucket,
# the access point Deny operator, coexistence with aws_s3_bucket_notification, destroy with pending
# exports, the sync root-rule prefix with a file system prefix, and S3 Files Endpoint access.

variable "subnet_id" {
  description = "Existing subnet in the sandbox VPC for the single mount target."
  type        = string
}

variable "security_group_id" {
  description = "Existing security group that allows inbound TCP 2049 from the client."
  type        = string
}

variable "client_role_arn" {
  description = "Existing IAM role in the sandbox account used as the mounting client."
  type        = string
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "s3files-it"
}

run "file_system" {
  command = apply

  variables {
    network = {
      security_group_ids = [var.security_group_id]
      mount_targets = {
        a = {
          subnet_id = var.subnet_id
        }
      }
    }
    access_points = {
      app = {
        posix_user = {
          uid = 1000
          gid = 1000
        }
        root_directory = {
          path = "/app"
          creation_permissions = {
            owner_uid   = 1000
            owner_gid   = 1000
            permissions = "0750"
          }
        }
      }
    }
    clients = {
      app = {
        role_arn         = var.client_role_arn
        access           = "write"
        access_point_key = "app"
      }
    }
    synchronization = {
      create = true
    }
  }

  assert {
    condition     = aws_s3files_file_system.this.status == "available"
    error_message = "The file system must reach the available state."
  }

  assert {
    condition     = aws_s3files_file_system.this.kms_key_id == data.aws_kms_key.this.arn
    error_message = "AWS must store the key ARN as given, or every plan replaces the file system."
  }

  assert {
    condition     = jsondecode(aws_s3files_file_system_policy.this.policy).Version == "2012-10-17"
    error_message = "The stored file system policy must keep Version 2012-10-17."
  }

  assert {
    condition     = contains([for statement in jsondecode(aws_s3files_file_system_policy.this.policy).Statement : statement.Sid], "DenyClientapp")
    error_message = "AWS must accept the access point Deny statement."
  }

  assert {
    condition     = length(aws_s3files_mount_target.this) == 1
    error_message = "The mount target must be created."
  }
}
