# Unit tests for security/kms. Mock providers only: no credentials, no AWS calls.
# Primary Region us-east-1, replica Region us-west-2, example account 111122223333.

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
      arn    = "arn:aws:kms:us-east-1:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab"
      key_id = "mrk-1234abcd12ab34cd56ef1234567890ab"
    }
  }

  mock_resource "aws_kms_alias" {
    defaults = {
      arn = "arn:aws:kms:us-east-1:111122223333:alias/orders-dev-data"
    }
  }
}

mock_provider "aws" {
  alias = "replica"

  mock_data "aws_region" {
    defaults = {
      region = "us-west-2"
    }
  }

  mock_resource "aws_kms_replica_key" {
    defaults = {
      arn    = "arn:aws:kms:us-west-2:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab"
      key_id = "mrk-1234abcd12ab34cd56ef1234567890ab"
    }
  }

  mock_resource "aws_kms_alias" {
    defaults = {
      arn = "arn:aws:kms:us-west-2:111122223333:alias/orders-dev-data"
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "data"
}

# ---------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------

run "defaults" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  assert {
    condition     = aws_kms_alias.this.name == "alias/orders-dev-data"
    error_message = "Alias must be alias/<application>-<environment>-<name>."
  }

  assert {
    condition     = output.name == "alias/orders-dev-data"
    error_message = "Output name must be the alias name."
  }

  assert {
    condition     = aws_kms_key.this.description == "KMS key orders-dev-data"
    error_message = "Default description must be \"KMS key <rendered_name>\"."
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation == true && aws_kms_key.this.rotation_period_in_days == 365
    error_message = "Rotation must be on at 365 days for a symmetric key."
  }

  assert {
    condition     = aws_kms_key.this.deletion_window_in_days == 30
    error_message = "Default deletion window must be 30 days."
  }

  assert {
    condition     = aws_kms_key.this.customer_master_key_spec == "SYMMETRIC_DEFAULT" && aws_kms_key.this.key_usage == "ENCRYPT_DECRYPT"
    error_message = "Default key must be SYMMETRIC_DEFAULT / ENCRYPT_DECRYPT."
  }

  assert {
    condition     = aws_kms_key.this.multi_region == false && aws_kms_key.this.bypass_policy_lockout_safety_check == false
    error_message = "Default key must be single-Region with the lockout safety check on."
  }

  assert {
    condition = aws_kms_key.this.tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-data"
      ManagedBy   = "Terraform"
    })
    error_message = "Key must carry exactly the four governance tags by default."
  }

  assert {
    condition     = length(jsondecode(aws_kms_key.this.policy).Statement) == 1
    error_message = "Default policy must hold only the root statement."
  }

  assert {
    condition     = jsondecode(aws_kms_key.this.policy).Version == "2012-10-17"
    error_message = "Policy version must be 2012-10-17."
  }

  assert {
    condition = (
      jsondecode(aws_kms_key.this.policy).Statement[0].Sid == "EnableRootAccountPermissions" &&
      jsondecode(aws_kms_key.this.policy).Statement[0].Principal.AWS == "arn:aws:iam::111122223333:root" &&
      jsondecode(aws_kms_key.this.policy).Statement[0].Action == "kms:*" &&
      jsondecode(aws_kms_key.this.policy).Statement[0].Resource == "*"
    )
    error_message = "First statement must grant kms:* to the account root."
  }

  assert {
    condition     = length(aws_kms_replica_key.this) == 0 && length(aws_kms_alias.replica) == 0
    error_message = "No replica by default."
  }

  assert {
    condition     = output.replica_arn == null && output.replica_id == null && output.replica_alias_arn == null
    error_message = "Replica outputs must be null without a replica."
  }
}

run "environment_label_only" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_kms_alias.this.name == "alias/orders-prod-data"
    error_message = "Alias must follow the environment label."
  }

  assert {
    condition = (
      aws_kms_key.this.enable_key_rotation == true &&
      aws_kms_key.this.rotation_period_in_days == 365 &&
      aws_kms_key.this.deletion_window_in_days == 30 &&
      aws_kms_key.this.multi_region == false &&
      length(jsondecode(aws_kms_key.this.policy).Statement) == 1
    )
    error_message = "prod must use the same defaults as dev."
  }
}

run "tag_precedence" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    tags = {
      Application = "caller"
      Environment = "caller"
      Name        = "caller"
      ManagedBy   = "caller"
      Team        = "payments"
    }
  }

  assert {
    condition = (
      aws_kms_key.this.tags["Application"] == "orders" &&
      aws_kms_key.this.tags["Environment"] == "dev" &&
      aws_kms_key.this.tags["Name"] == "orders-dev-data" &&
      aws_kms_key.this.tags["ManagedBy"] == "Terraform"
    )
    error_message = "Governance tags must win over caller tags."
  }

  assert {
    condition     = aws_kms_key.this.tags["Team"] == "payments"
    error_message = "Caller tags must be kept."
  }
}

run "principal_statements" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    administrator_arns = ["arn:aws:iam::111122223333:role/kms-admin"]
    key_user_arns = {
      api = "arn:aws:iam::111122223333:role/orders-api"
    }
    decrypt_only_arns = {
      reader = "arn:aws:iam::111122223333:role/service/orders-reader"
    }
    grant_user_arns = {
      ebs = "arn:aws:iam::111122223333:role/orders-ebs"
    }
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key.this.policy).Statement : s.Sid] == ["EnableRootAccountPermissions", "KeyAdministrators", "KeyUsers", "DecryptOnly", "GrantUsers"]
    error_message = "Statements must follow the fixed order."
  }

  assert {
    condition = toset([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "KeyAdministrators"][0].Action) == toset([
      "kms:Create*",
      "kms:Describe*",
      "kms:Enable*",
      "kms:List*",
      "kms:Put*",
      "kms:Update*",
      "kms:Revoke*",
      "kms:Disable*",
      "kms:Get*",
      "kms:Delete*",
      "kms:TagResource",
      "kms:UntagResource",
      "kms:ScheduleKeyDeletion",
      "kms:CancelKeyDeletion",
      "kms:RotateKeyOnDemand",
    ])
    error_message = "Administrator actions must match the AWS default list without multi-Region actions."
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "KeyAdministrators"][0].Principal.AWS == ["arn:aws:iam::111122223333:role/kms-admin"]
    error_message = "Administrator principal must be the given role."
  }

  assert {
    condition = toset([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Action) == toset([
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
      "kms:GenerateDataKey",
      "kms:GenerateDataKeyWithoutPlaintext",
      "kms:DescribeKey",
    ])
    error_message = "Symmetric key users must get the symmetric encryption action set."
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Principal.AWS == ["arn:aws:iam::111122223333:role/orders-api"]
    error_message = "Key user principal must be the given role."
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "DecryptOnly"][0].Action == ["kms:Decrypt"]
    error_message = "Decrypt-only principals must get kms:Decrypt only."
  }

  assert {
    condition = (
      toset([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "GrantUsers"][0].Action) == toset(["kms:CreateGrant", "kms:ListGrants", "kms:RevokeGrant"]) &&
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "GrantUsers"][0].Condition.Bool["kms:GrantIsForAWSResource"] == "true"
    )
    error_message = "Grant users must get CreateGrant, ListGrants and RevokeGrant with GrantIsForAWSResource = true."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement."
  }

  assert {
    condition     = alltrue([for s in jsondecode(aws_kms_key.this.policy).Statement : s.Resource == "*"])
    error_message = "Every key policy statement uses Resource \"*\" (the key itself)."
  }
}

run "multi_region_admin_actions" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region       = true
    administrator_arns = ["arn:aws:iam::111122223333:role/kms-admin"]
  }

  assert {
    condition = (
      contains([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "KeyAdministrators"][0].Action, "kms:ReplicateKey") &&
      contains([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "KeyAdministrators"][0].Action, "kms:UpdatePrimaryRegion")
    )
    error_message = "multi_region must add ReplicateKey and UpdatePrimaryRegion to the administrator actions."
  }

  assert {
    condition     = aws_kms_key.this.multi_region == true && length(aws_kms_replica_key.this) == 0
    error_message = "multi_region alone must not create a replica."
  }
}

run "service_principal_conditions" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    service_principals = {
      sns = {
        service         = "sns.amazonaws.com"
        actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
        source_accounts = ["111122223333"]
      }
      events = {
        service     = "events.amazonaws.com"
        actions     = ["kms:GenerateDataKey"]
        source_arns = ["arn:aws:events:us-east-1:111122223333:rule/orders"]
      }
      logs = {
        service = "logs.us-east-1.amazonaws.com"
        actions = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
        encryption_context = {
          "aws:logs:arn" = "arn:aws:logs:us-east-1:111122223333:log-group:orders"
        }
      }
      rds = {
        service         = "rds.amazonaws.com"
        actions         = ["kms:Decrypt", "kms:CreateGrant"]
        source_accounts = ["111122223333"]
      }
    }
  }

  assert {
    condition = (
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-sns"][0].Principal.Service == "sns.amazonaws.com" &&
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-sns"][0].Condition.StringEquals["aws:SourceAccount"] == ["111122223333"]
    )
    error_message = "Source accounts must render as StringEquals aws:SourceAccount."
  }

  assert {
    condition = (
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-events"][0].Condition.ArnLike["aws:SourceArn"] == ["arn:aws:events:us-east-1:111122223333:rule/orders"] &&
      !can([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-events"][0].Condition.ArnEquals)
    )
    error_message = "Source ARNs must render as ArnLike aws:SourceArn."
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-logs"][0].Condition.StringEquals["kms:EncryptionContext:aws:logs:arn"] == ["arn:aws:logs:us-east-1:111122223333:log-group:orders"]
    error_message = "Encryption context must render as StringEquals kms:EncryptionContext:<key>."
  }

  assert {
    condition = (
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-rds"][0].Action == ["kms:Decrypt"] &&
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-rds-CreateGrant"][0].Action == ["kms:CreateGrant"] &&
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-rds-CreateGrant"][0].Condition.Bool["kms:GrantIsForAWSResource"] == "true" &&
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-rds-CreateGrant"][0].Condition.StringEquals["aws:SourceAccount"] == ["111122223333"]
    )
    error_message = "kms:CreateGrant must split into its own statement with GrantIsForAWSResource and the same source conditions."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.this.policy).Statement : (
        can(s.Condition.StringEquals["aws:SourceAccount"]) ||
        can(s.Condition.ArnLike["aws:SourceArn"]) ||
        length([for k in keys(try(s.Condition.StringEquals, {})) : k if startswith(k, "kms:EncryptionContext:")]) > 0
      ) if can(s.Principal.Service)
    ])
    error_message = "Every service statement must carry a source account, source ARN or encryption-context condition."
  }

  assert {
    condition     = length(jsondecode(aws_kms_key.this.policy).Statement) == 6
    error_message = "Expected root plus five service statements (rds split in two)."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (service principals)."
  }
}

run "asymmetric_dnssec" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "ECC_NIST_P256"
    key_user_arns = {
      signer = "arn:aws:iam::111122223333:role/dns-signer"
    }
    service_principals = {
      dnssec = {
        service         = "dnssec-route53.amazonaws.com"
        actions         = ["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign", "kms:CreateGrant"]
        source_accounts = ["111122223333"]
        source_arns     = ["arn:aws:route53:::hostedzone/*"]
      }
    }
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "SIGN_VERIFY" && aws_kms_key.this.customer_master_key_spec == "ECC_NIST_P256"
    error_message = "Key must be SIGN_VERIFY / ECC_NIST_P256."
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation != true
    error_message = "Rotation must be off for an asymmetric key."
  }

  assert {
    condition     = toset([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Action) == toset(["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign", "kms:Verify"])
    error_message = "SIGN_VERIFY key users must get DescribeKey, GetPublicKey, Sign and Verify."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.this.policy).Statement :
      length(setintersection(toset(flatten([s.Action])), toset(["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey"]))) == 0
    ])
    error_message = "An asymmetric signing key must not grant Encrypt, Decrypt or GenerateDataKey."
  }

  assert {
    condition = (
      toset([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-dnssec"][0].Action) == toset(["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign"]) &&
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-dnssec"][0].Principal.Service == "dnssec-route53.amazonaws.com" &&
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-dnssec"][0].Condition.ArnLike["aws:SourceArn"] == ["arn:aws:route53:::hostedzone/*"] &&
      [for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "Service-dnssec-CreateGrant"][0].Condition.Bool["kms:GrantIsForAWSResource"] == "true"
    )
    error_message = "DNSSEC statements must match the Route 53 requirements."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (DNSSEC)."
  }
}

run "asymmetric_encryption_key_users" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "ENCRYPT_DECRYPT"
    key_spec  = "RSA_2048"
    key_user_arns = {
      app = "arn:aws:iam::111122223333:role/orders-app"
    }
  }

  assert {
    condition     = toset([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Action) == toset(["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:DescribeKey", "kms:GetPublicKey"])
    error_message = "asymmetric encryption key users must get exactly the asymmetric encryption action set."
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation != true
    error_message = "Rotation must be off for a asymmetric encryption key."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (asymmetric encryption)."
  }
}

run "mac_key_users" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "GENERATE_VERIFY_MAC"
    key_spec  = "HMAC_256"
    key_user_arns = {
      app = "arn:aws:iam::111122223333:role/orders-app"
    }
  }

  assert {
    condition     = toset([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Action) == toset(["kms:DescribeKey", "kms:GenerateMac", "kms:VerifyMac"])
    error_message = "MAC key users must get exactly the MAC action set."
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation != true
    error_message = "Rotation must be off for a MAC key."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (MAC)."
  }
}

run "key_agreement_key_users" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "ECC_NIST_P256"
    key_user_arns = {
      app = "arn:aws:iam::111122223333:role/orders-app"
    }
  }

  assert {
    condition     = toset([for s in jsondecode(aws_kms_key.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Action) == toset(["kms:DescribeKey", "kms:GetPublicKey", "kms:DeriveSharedSecret"])
    error_message = "key agreement key users must get exactly the key agreement action set."
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation != true
    error_message = "Rotation must be off for a key agreement key."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (key agreement)."
  }
}

# Allowed key_usage and key_spec pairs (standard 3.3). The runs above already cover
# SYMMETRIC_DEFAULT and RSA_2048 for ENCRYPT_DECRYPT, ECC_NIST_P256 for SIGN_VERIFY and
# KEY_AGREEMENT, and HMAC_256 for GENERATE_VERIFY_MAC.

run "pair_encrypt_decrypt_rsa_4096" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "ENCRYPT_DECRYPT"
    key_spec  = "RSA_4096"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "ENCRYPT_DECRYPT" && aws_kms_key.this.customer_master_key_spec == "RSA_4096"
    error_message = "ENCRYPT_DECRYPT / RSA_4096 must be accepted."
  }
}

run "pair_encrypt_decrypt_sm2" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "ENCRYPT_DECRYPT"
    key_spec  = "SM2"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "ENCRYPT_DECRYPT" && aws_kms_key.this.customer_master_key_spec == "SM2"
    error_message = "ENCRYPT_DECRYPT / SM2 must be accepted (China Regions only; no Region check)."
  }
}

run "pair_sign_verify_rsa_3072" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "RSA_3072"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "SIGN_VERIFY" && aws_kms_key.this.customer_master_key_spec == "RSA_3072"
    error_message = "SIGN_VERIFY / RSA_3072 must be accepted."
  }
}

run "pair_sign_verify_ml_dsa_65" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "ML_DSA_65"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "SIGN_VERIFY" && aws_kms_key.this.customer_master_key_spec == "ML_DSA_65"
    error_message = "SIGN_VERIFY / ML_DSA_65 must be accepted."
  }
}

run "pair_sign_verify_ecc_nist_edwards25519" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "ECC_NIST_EDWARDS25519"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "SIGN_VERIFY" && aws_kms_key.this.customer_master_key_spec == "ECC_NIST_EDWARDS25519"
    error_message = "SIGN_VERIFY / ECC_NIST_EDWARDS25519 must be accepted."
  }
}

run "pair_sign_verify_ecc_secg_p256k1" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "ECC_SECG_P256K1"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "SIGN_VERIFY" && aws_kms_key.this.customer_master_key_spec == "ECC_SECG_P256K1"
    error_message = "SIGN_VERIFY / ECC_SECG_P256K1 must be accepted."
  }
}

run "pair_sign_verify_sm2" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "SM2"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "SIGN_VERIFY" && aws_kms_key.this.customer_master_key_spec == "SM2"
    error_message = "SIGN_VERIFY / SM2 must be accepted (China Regions only; no Region check)."
  }
}

run "pair_mac_hmac_512" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "GENERATE_VERIFY_MAC"
    key_spec  = "HMAC_512"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "GENERATE_VERIFY_MAC" && aws_kms_key.this.customer_master_key_spec == "HMAC_512"
    error_message = "GENERATE_VERIFY_MAC / HMAC_512 must be accepted."
  }
}

run "pair_key_agreement_ecc_nist_p521" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "ECC_NIST_P521"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "KEY_AGREEMENT" && aws_kms_key.this.customer_master_key_spec == "ECC_NIST_P521"
    error_message = "KEY_AGREEMENT / ECC_NIST_P521 must be accepted."
  }
}

run "pair_key_agreement_sm2" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "SM2"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "KEY_AGREEMENT" && aws_kms_key.this.customer_master_key_spec == "SM2"
    error_message = "KEY_AGREEMENT / SM2 must be accepted (China Regions only; no Region check)."
  }
}

run "replica_service_principals_override" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    service_principals = {
      sns = {
        service         = "sns.amazonaws.com"
        actions         = ["kms:Decrypt"]
        source_accounts = ["111122223333"]
      }
    }
    replica = {
      create = true
      service_principals = {
        events = {
          service     = "events.amazonaws.com"
          actions     = ["kms:GenerateDataKey"]
          source_arns = ["arn:aws:events:us-west-2:111122223333:rule/orders"]
        }
      }
    }
  }

  assert {
    condition = (
      contains([for s in jsondecode(aws_kms_replica_key.this[0].policy).Statement : s.Sid], "Service-events") &&
      !contains([for s in jsondecode(aws_kms_replica_key.this[0].policy).Statement : s.Sid], "Service-sns") &&
      contains([for s in jsondecode(aws_kms_key.this.policy).Statement : s.Sid], "Service-sns")
    )
    error_message = "replica.service_principals must replace the primary's service statements in the replica policy only."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (primary)."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_replica_key.this[0].policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (replica)."
  }
}

run "boundaries_low" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    deletion_window_in_days = 7
    rotation = {
      period_in_days = 90
    }
  }

  assert {
    condition     = aws_kms_key.this.deletion_window_in_days == 7 && aws_kms_key.this.rotation_period_in_days == 90
    error_message = "Window 7 and rotation 90 must be accepted."
  }
}

run "boundaries_high" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    deletion_window_in_days = 30
    rotation = {
      period_in_days = 2560
    }
  }

  assert {
    condition     = aws_kms_key.this.deletion_window_in_days == 30 && aws_kms_key.this.rotation_period_in_days == 2560
    error_message = "Window 30 and rotation 2560 must be accepted."
  }
}

run "alias_256_passes" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    # alias/orders-dev- (17 characters) + 239 = 256, the maximum.
    name = format("%0239d", 0)
  }

  assert {
    condition     = length(aws_kms_alias.this.name) == 256
    error_message = "A 256-character alias must be accepted."
  }
}

run "rotation_disabled_explicitly" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    rotation = {
      enabled = false
    }
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation != true
    error_message = "rotation.enabled = false must pass null to enable_key_rotation."
  }
}

# ---------------------------------------------------------------------------
# Negative runs
# ---------------------------------------------------------------------------

run "window_6_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    deletion_window_in_days = 6
  }

  expect_failures = [var.deletion_window_in_days]
}

run "window_31_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    deletion_window_in_days = 31
  }

  expect_failures = [var.deletion_window_in_days]
}

run "rotation_89_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    rotation = {
      period_in_days = 89
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_2561_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    rotation = {
      period_in_days = 2561
    }
  }

  expect_failures = [var.rotation]
}

run "environment_qa_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "alias_invalid_character_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    name = "my.app"
  }

  expect_failures = [var.name]
}

run "alias_too_long_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    # alias/orders-dev- (17 characters) + 240 = 257, one over the limit.
    name = format("%0240d", 0)
  }

  expect_failures = [var.name]
}

run "alias_aws_prefix_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    application = "aws/orders"
  }

  expect_failures = [var.name]
}

run "description_too_long_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    description = format("%8193s", "x")
  }

  expect_failures = [var.description]
}

run "key_usage_invalid_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "ENCAPSULATE_DECAPSULATE"
  }

  expect_failures = [var.key_usage]
}

run "key_spec_invalid_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_spec = "ML_KEM_768"
  }

  expect_failures = [var.key_spec]
}

run "pair_symmetric_default_sign_verify_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "SYMMETRIC_DEFAULT"
  }

  expect_failures = [var.key_spec]
}

run "pair_rsa_2048_mac_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "GENERATE_VERIFY_MAC"
    key_spec  = "RSA_2048"
  }

  expect_failures = [var.key_spec]
}

run "pair_hmac_256_encrypt_decrypt_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "ENCRYPT_DECRYPT"
    key_spec  = "HMAC_256"
  }

  expect_failures = [var.key_spec]
}

run "pair_ecc_nist_p256_encrypt_decrypt_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "ENCRYPT_DECRYPT"
    key_spec  = "ECC_NIST_P256"
  }

  expect_failures = [var.key_spec]
}

run "pair_ecc_nist_p256_mac_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "GENERATE_VERIFY_MAC"
    key_spec  = "ECC_NIST_P256"
  }

  expect_failures = [var.key_spec]
}

run "pair_ml_dsa_44_encrypt_decrypt_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "ENCRYPT_DECRYPT"
    key_spec  = "ML_DSA_44"
  }

  expect_failures = [var.key_spec]
}

run "pair_ecc_secg_p256k1_key_agreement_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "ECC_SECG_P256K1"
  }

  expect_failures = [var.key_spec]
}

run "pair_ecc_nist_edwards25519_key_agreement_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "ECC_NIST_EDWARDS25519"
  }

  expect_failures = [var.key_spec]
}

run "pair_rsa_2048_key_agreement_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "RSA_2048"
  }

  expect_failures = [var.key_spec]
}

run "administrator_user_arn_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    administrator_arns = ["arn:aws:iam::111122223333:user/alice"]
  }

  expect_failures = [var.administrator_arns]
}

run "key_user_wrong_service_arn_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_user_arns = {
      topic = "arn:aws:sns:us-east-1:111122223333:orders"
    }
  }

  expect_failures = [var.key_user_arns]
}

run "decrypt_only_malformed_arn_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    decrypt_only_arns = {
      reader = "orders-reader"
    }
  }

  expect_failures = [var.decrypt_only_arns]
}

run "grant_user_malformed_arn_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    grant_user_arns = {
      ebs = "arn:aws:iam::111122223333:role/"
    }
  }

  expect_failures = [var.grant_user_arns]
}

run "other_account_arn_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_user_arns = {
      partner = "arn:aws:iam::444455556666:role/partner"
    }
  }

  expect_failures = [aws_kms_key.this]
}

run "wrong_partition_arn_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    administrator_arns = ["arn:aws-cn:iam::111122223333:role/kms-admin"]
  }

  expect_failures = [aws_kms_key.this]
}

run "service_principal_no_condition_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    service_principals = {
      sns = {
        service = "sns.amazonaws.com"
        actions = ["kms:Decrypt"]
      }
    }
  }

  expect_failures = [var.service_principals]
}

run "service_principal_bad_service_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    service_principals = {
      bad = {
        service         = "sns.example.com"
        actions         = ["kms:Decrypt"]
        source_accounts = ["111122223333"]
      }
    }
  }

  expect_failures = [var.service_principals]
}

run "service_principal_bad_action_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    service_principals = {
      sns = {
        service         = "sns.amazonaws.com"
        actions         = ["Decrypt"]
        source_accounts = ["111122223333"]
      }
    }
  }

  expect_failures = [var.service_principals]
}

run "service_principal_bad_account_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    service_principals = {
      sns = {
        service         = "sns.amazonaws.com"
        actions         = ["kms:Decrypt"]
        source_accounts = ["12345"]
      }
    }
  }

  expect_failures = [var.service_principals]
}

run "service_principal_bad_source_arn_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    service_principals = {
      events = {
        service     = "events.amazonaws.com"
        actions     = ["kms:GenerateDataKey"]
        source_arns = ["rule/orders"]
      }
    }
  }

  expect_failures = [var.service_principals]
}

run "encryption_context_on_asymmetric_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "ECC_NIST_P256"
    service_principals = {
      signer = {
        service = "dnssec-route53.amazonaws.com"
        actions = ["kms:Sign"]
        encryption_context = {
          purpose = "dnssec"
        }
      }
    }
  }

  expect_failures = [var.service_principals]
}

run "decrypt_only_on_sign_verify_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "ECC_NIST_P256"
    decrypt_only_arns = {
      reader = "arn:aws:iam::111122223333:role/orders-reader"
    }
  }

  expect_failures = [var.decrypt_only_arns]
}

run "rotation_enabled_on_asymmetric_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "ECC_NIST_P256"
    rotation = {
      enabled = true
    }
  }

  expect_failures = [var.rotation]
}

run "replica_without_multi_region_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    replica = {
      create = true
    }
  }

  expect_failures = [var.replica]
}

run "replica_window_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create                  = true
      deletion_window_in_days = 31
    }
  }

  expect_failures = [var.replica]
}

run "replica_description_too_long_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create      = true
      description = format("%8193s", "x")
    }
  }

  expect_failures = [var.replica]
}

run "replica_service_principal_no_condition_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create = true
      service_principals = {
        sns = {
          service = "sns.amazonaws.com"
          actions = ["kms:Decrypt"]
        }
      }
    }
  }

  expect_failures = [var.replica]
}

run "service_principal_kms_star_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    service_principals = {
      rds = {
        service         = "rds.amazonaws.com"
        actions         = ["kms:Decrypt", "kms:*"]
        source_accounts = ["111122223333"]
      }
    }
  }

  expect_failures = [var.service_principals]
}

run "service_principal_create_wildcard_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    service_principals = {
      rds = {
        service         = "rds.amazonaws.com"
        actions         = ["kms:Decrypt", "kms:Create*"]
        source_accounts = ["111122223333"]
      }
    }
  }

  expect_failures = [var.service_principals]
}

run "service_principal_lowercase_creategrant_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    service_principals = {
      rds = {
        service         = "rds.amazonaws.com"
        actions         = ["kms:Decrypt", "kms:creategrant"]
        source_accounts = ["111122223333"]
      }
    }
  }

  expect_failures = [var.service_principals]
}

run "replica_service_principal_kms_star_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create = true
      service_principals = {
        rds = {
          service         = "rds.amazonaws.com"
          actions         = ["kms:*"]
          source_accounts = ["111122223333"]
        }
      }
    }
  }

  expect_failures = [var.replica]
}

run "replica_service_principal_create_wildcard_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create = true
      service_principals = {
        rds = {
          service         = "rds.amazonaws.com"
          actions         = ["kms:Create*"]
          source_accounts = ["111122223333"]
        }
      }
    }
  }

  expect_failures = [var.replica]
}

run "replica_service_principal_bad_service_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create = true
      service_principals = {
        bad = {
          service         = "sns.example.com"
          actions         = ["kms:Decrypt"]
          source_accounts = ["111122223333"]
        }
      }
    }
  }

  expect_failures = [var.replica]
}

run "replica_service_principal_bad_account_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create = true
      service_principals = {
        sns = {
          service         = "sns.amazonaws.com"
          actions         = ["kms:Decrypt"]
          source_accounts = ["12345"]
        }
      }
    }
  }

  expect_failures = [var.replica]
}

run "replica_service_principal_bad_source_arn_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create = true
      service_principals = {
        events = {
          service     = "events.amazonaws.com"
          actions     = ["kms:GenerateDataKey"]
          source_arns = ["rule/orders"]
        }
      }
    }
  }

  expect_failures = [var.replica]
}

run "replica_encryption_context_on_asymmetric_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    key_usage    = "SIGN_VERIFY"
    key_spec     = "ECC_NIST_P256"
    multi_region = true
    replica = {
      create = true
      service_principals = {
        signer = {
          service         = "dnssec-route53.amazonaws.com"
          actions         = ["kms:Sign"]
          source_accounts = ["111122223333"]
          encryption_context = {
            purpose = "dnssec"
          }
        }
      }
    }
  }

  expect_failures = [var.replica]
}

run "replica_service_principal_lowercase_creategrant_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create = true
      service_principals = {
        rds = {
          service         = "rds.amazonaws.com"
          actions         = ["kms:Decrypt", "kms:creategrant"]
          source_accounts = ["111122223333"]
        }
      }
    }
  }

  expect_failures = [var.replica]
}

run "service_principal_admin_action_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    service_principals = {
      rds = {
        service         = "rds.amazonaws.com"
        actions         = ["kms:Decrypt", "kms:PutKeyPolicy"]
        source_accounts = ["111122223333"]
      }
    }
  }

  expect_failures = [var.service_principals]
}

run "replica_service_principal_admin_action_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create = true
      service_principals = {
        rds = {
          service         = "rds.amazonaws.com"
          actions         = ["kms:Decrypt", "kms:ScheduleKeyDeletion"]
          source_accounts = ["111122223333"]
        }
      }
    }
  }

  expect_failures = [var.replica]
}

run "replica_name_too_long_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    # orders-dev- (11 characters) + 239 = 250; the alias (256) passes, <rendered_name>-replica (258) does not.
    name         = format("%0239d", 0)
    multi_region = true
    replica = {
      create = true
    }
  }

  expect_failures = [var.replica]
}

run "replica_same_region_fails" {
  command = plan

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create = true
    }
  }

  override_data {
    target = data.aws_region.replica
    values = {
      region = "us-east-1"
    }
  }

  expect_failures = [aws_kms_replica_key.this]
}

# Last run on purpose: it is the only apply run, and without state_key (Terraform 1.10+) its
# in-memory state would otherwise be shared with the plan runs after it.
run "replica" {
  command = apply

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  variables {
    multi_region = true
    replica = {
      create = true
    }
  }

  assert {
    condition     = aws_kms_replica_key.this[0].primary_key_arn == aws_kms_key.this.arn
    error_message = "Replica primary_key_arn must be the primary key ARN."
  }

  assert {
    condition     = aws_kms_replica_key.this[0].policy == aws_kms_key.this.policy
    error_message = "Replica policy must equal the primary policy by default."
  }

  assert {
    condition = (
      aws_kms_replica_key.this[0].deletion_window_in_days == 30 &&
      aws_kms_replica_key.this[0].bypass_policy_lockout_safety_check == false &&
      aws_kms_replica_key.this[0].description == "KMS key orders-dev-data"
    )
    error_message = "Replica defaults: window 30, lockout check on, primary description."
  }

  assert {
    condition = aws_kms_replica_key.this[0].tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-data-replica"
      ManagedBy   = "Terraform"
    })
    error_message = "Replica must carry the governance tags with Name <rendered_name>-replica."
  }

  assert {
    condition     = aws_kms_alias.replica[0].name == "alias/orders-dev-data"
    error_message = "Replica alias must use the primary alias name."
  }

  assert {
    condition     = output.replica_arn != null && output.replica_id != null && output.replica_alias_arn != null
    error_message = "Replica outputs must be set when replica.create = true."
  }

  assert {
    condition     = output.replica_arn == "arn:aws:kms:us-west-2:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab"
    error_message = "replica_arn must come from the replica key."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (primary)."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_replica_key.this[0].policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (replica)."
  }
}
