mock_provider "aws" {
  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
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

  mock_resource "aws_kms_replica_key" {
    defaults = {
      arn    = "arn:aws:kms:us-west-2:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab"
      key_id = "mrk-1234abcd12ab34cd56ef1234567890ab"
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "data"
}

run "defaults" {
  command = plan

  assert {
    condition     = aws_kms_alias.this.name == "alias/orders-dev-data"
    error_message = "Alias must be alias/<application>-<environment>-<name>."
  }

  assert {
    condition     = output.alias == "alias/orders-dev-data"
    error_message = "Output alias must be the alias name."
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
    condition     = length(jsondecode(aws_kms_key_policy.this.policy).Statement) == 1
    error_message = "Default policy must hold only the root statement."
  }

  assert {
    condition     = jsondecode(aws_kms_key_policy.this.policy).Version == "2012-10-17"
    error_message = "Policy version must be 2012-10-17."
  }

  assert {
    condition = (
      jsondecode(aws_kms_key_policy.this.policy).Statement[0].Sid == "EnableRootAccountPermissions" &&
      jsondecode(aws_kms_key_policy.this.policy).Statement[0].Principal.AWS == "arn:aws:iam::111122223333:root" &&
      jsondecode(aws_kms_key_policy.this.policy).Statement[0].Action == "kms:*" &&
      jsondecode(aws_kms_key_policy.this.policy).Statement[0].Resource == "*"
    )
    error_message = "First statement must grant kms:* to the account root."
  }

  assert {
    condition     = length(aws_kms_replica_key.this) == 0 && length(aws_kms_alias.replica) == 0
    error_message = "No replica by default."
  }

  assert {
    condition     = length(aws_kms_grant.this) == 0
    error_message = "No grant by default."
  }

  assert {
    condition     = aws_kms_key.this.is_enabled == true && aws_kms_key_policy.this.bypass_policy_lockout_safety_check == false
    error_message = "The key must be enabled and the key policy lockout check on by default."
  }
}

run "environment_label_only" {
  command = plan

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
      length(jsondecode(aws_kms_key_policy.this.policy).Statement) == 1
    )
    error_message = "prod must use the same defaults as dev."
  }
}

run "tag_precedence" {
  command = plan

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
    condition     = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s.Sid] == ["EnableRootAccountPermissions", "KeyAdministrators", "KeyUsers", "DecryptOnly", "GrantUsers"]
    error_message = "Statements must follow the fixed order."
  }

  assert {
    condition = toset([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "KeyAdministrators"][0].Action) == toset([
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
    condition     = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "KeyAdministrators"][0].Principal.AWS == ["arn:aws:iam::111122223333:role/kms-admin"]
    error_message = "Administrator principal must be the given role."
  }

  assert {
    condition = toset([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Action) == toset([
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
    condition     = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Principal.AWS == ["arn:aws:iam::111122223333:role/orders-api"]
    error_message = "Key user principal must be the given role."
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "DecryptOnly"][0].Action == ["kms:Decrypt"]
    error_message = "Decrypt-only principals must get kms:Decrypt only."
  }

  assert {
    condition = (
      toset([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "GrantUsers"][0].Action) == toset(["kms:CreateGrant", "kms:ListGrants", "kms:RevokeGrant"]) &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "GrantUsers"][0].Condition.Bool["kms:GrantIsForAWSResource"] == "true"
    )
    error_message = "Grant users must get CreateGrant, ListGrants and RevokeGrant with GrantIsForAWSResource = true."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key_policy.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement."
  }

  assert {
    condition     = alltrue([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s.Resource == "*"])
    error_message = "Every key policy statement uses Resource \"*\" (the key itself)."
  }
}

run "multi_region_admin_actions" {
  command = plan

  variables {
    multi_region       = true
    administrator_arns = ["arn:aws:iam::111122223333:role/kms-admin"]
  }

  assert {
    condition = (
      contains([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "KeyAdministrators"][0].Action, "kms:ReplicateKey") &&
      contains([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "KeyAdministrators"][0].Action, "kms:UpdatePrimaryRegion")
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
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-sns"][0].Principal.Service == "sns.amazonaws.com" &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-sns"][0].Condition.StringEquals["aws:SourceAccount"] == ["111122223333"]
    )
    error_message = "Source accounts must render as StringEquals aws:SourceAccount."
  }

  assert {
    condition = (
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-events"][0].Condition.ArnLike["aws:SourceArn"] == ["arn:aws:events:us-east-1:111122223333:rule/orders"] &&
      !can([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-events"][0].Condition.ArnEquals)
    )
    error_message = "Source ARNs must render as ArnLike aws:SourceArn."
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-logs"][0].Condition.StringEquals["kms:EncryptionContext:aws:logs:arn"] == ["arn:aws:logs:us-east-1:111122223333:log-group:orders"]
    error_message = "Encryption context must render as StringEquals kms:EncryptionContext:<key>."
  }

  assert {
    condition = (
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-rds"][0].Action == ["kms:Decrypt"] &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-rds-CreateGrant"][0].Action == ["kms:CreateGrant"] &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-rds-CreateGrant"][0].Condition.Bool["kms:GrantIsForAWSResource"] == "true" &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-rds-CreateGrant"][0].Condition.StringEquals["aws:SourceAccount"] == ["111122223333"]
    )
    error_message = "kms:CreateGrant must split into its own statement with GrantIsForAWSResource and the same source conditions."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key_policy.this.policy).Statement : (
        can(s.Condition.StringEquals["aws:SourceAccount"]) ||
        can(s.Condition.ArnLike["aws:SourceArn"]) ||
        length([for k in keys(try(s.Condition.StringEquals, {})) : k if startswith(k, "kms:EncryptionContext:")]) > 0
      ) if can(s.Principal.Service)
    ])
    error_message = "Every service statement must carry a source account, source ARN or encryption-context condition."
  }

  assert {
    condition     = length(jsondecode(aws_kms_key_policy.this.policy).Statement) == 6
    error_message = "Expected root plus five service statements (rds split in two)."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key_policy.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (service principals)."
  }
}

run "asymmetric_dnssec" {
  command = plan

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
    condition     = toset([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Action) == toset(["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign", "kms:Verify"])
    error_message = "SIGN_VERIFY key users must get DescribeKey, GetPublicKey, Sign and Verify."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key_policy.this.policy).Statement :
      length(setintersection(toset(flatten([s.Action])), toset(["kms:Encrypt", "kms:Decrypt", "kms:GenerateDataKey"]))) == 0
    ])
    error_message = "An asymmetric signing key must not grant Encrypt, Decrypt or GenerateDataKey."
  }

  assert {
    condition = (
      toset([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-dnssec"][0].Action) == toset(["kms:DescribeKey", "kms:GetPublicKey", "kms:Sign"]) &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-dnssec"][0].Principal.Service == "dnssec-route53.amazonaws.com" &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-dnssec"][0].Condition.ArnLike["aws:SourceArn"] == ["arn:aws:route53:::hostedzone/*"] &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-dnssec-CreateGrant"][0].Condition.Bool["kms:GrantIsForAWSResource"] == "true"
    )
    error_message = "DNSSEC statements must match the Route 53 requirements."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key_policy.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (DNSSEC)."
  }
}

run "asymmetric_encryption_key_users" {
  command = plan

  variables {
    key_usage = "ENCRYPT_DECRYPT"
    key_spec  = "RSA_2048"
    key_user_arns = {
      app = "arn:aws:iam::111122223333:role/orders-app"
    }
  }

  assert {
    condition     = toset([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Action) == toset(["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:DescribeKey", "kms:GetPublicKey"])
    error_message = "asymmetric encryption key users must get exactly the asymmetric encryption action set."
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation != true
    error_message = "Rotation must be off for a asymmetric encryption key."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key_policy.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (asymmetric encryption)."
  }
}

run "mac_key_users" {
  command = plan

  variables {
    key_usage = "GENERATE_VERIFY_MAC"
    key_spec  = "HMAC_256"
    key_user_arns = {
      app = "arn:aws:iam::111122223333:role/orders-app"
    }
  }

  assert {
    condition     = toset([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Action) == toset(["kms:DescribeKey", "kms:GenerateMac", "kms:VerifyMac"])
    error_message = "MAC key users must get exactly the MAC action set."
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation != true
    error_message = "Rotation must be off for a MAC key."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key_policy.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (MAC)."
  }
}

run "key_agreement_key_users" {
  command = plan

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "ECC_NIST_P256"
    key_user_arns = {
      app = "arn:aws:iam::111122223333:role/orders-app"
    }
  }

  assert {
    condition     = toset([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "KeyUsers"][0].Action) == toset(["kms:DescribeKey", "kms:GetPublicKey", "kms:DeriveSharedSecret"])
    error_message = "key agreement key users must get exactly the key agreement action set."
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation != true
    error_message = "Rotation must be off for a key agreement key."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_kms_key_policy.this.policy).Statement :
      s.Sid == "EnableRootAccountPermissions" || !contains(flatten([s.Action]), "kms:*")
    ])
    error_message = "kms:* must appear only in the account root statement (key agreement)."
  }
}

run "pair_encrypt_decrypt_rsa_4096" {
  command = plan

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

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "SM2"
  }

  assert {
    condition     = aws_kms_key.this.key_usage == "KEY_AGREEMENT" && aws_kms_key.this.customer_master_key_spec == "SM2"
    error_message = "KEY_AGREEMENT / SM2 must be accepted (China Regions only; no Region check)."
  }
}

run "boundaries_low" {
  command = plan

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

  variables {
    name = format("%0239d", 0)
  }

  assert {
    condition     = length(aws_kms_alias.this.name) == 256
    error_message = "A 256-character alias must be accepted."
  }
}

run "rotation_disabled_explicitly" {
  command = plan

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

run "outputs" {
  command = apply

  assert {
    condition = (
      output.id == "mrk-1234abcd12ab34cd56ef1234567890ab" &&
      output.arn == "arn:aws:kms:us-east-1:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab" &&
      output.alias == "alias/orders-dev-data"
    )
    error_message = "id, arn and alias must describe the primary key."
  }

  assert {
    condition     = aws_kms_key_policy.this.key_id == output.id && aws_kms_alias.this.target_key_id == output.id
    error_message = "The key policy and the alias must target the module's key."
  }
}

run "key_disabled" {
  command = plan

  variables {
    enabled        = false
    create_timeout = "5m"
  }

  assert {
    condition     = aws_kms_key.this.is_enabled == false && aws_kms_key.this.timeouts.create == "5m"
    error_message = "enabled and create_timeout must reach the key."
  }
}

run "lockout_check_bypassed" {
  command = plan

  variables {
    bypass_policy_lockout_safety_check = true
  }

  assert {
    condition     = aws_kms_key.this.bypass_policy_lockout_safety_check && aws_kms_key_policy.this.bypass_policy_lockout_safety_check
    error_message = "bypass_policy_lockout_safety_check must reach the key and the key policy."
  }
}

run "external_key_store" {
  command = plan

  variables {
    custom_key_store_id = "cks-1234567890abcdef0"
    xks_key_id          = "bb8562717f809024"
  }

  assert {
    condition     = aws_kms_key.this.custom_key_store_id == "cks-1234567890abcdef0" && aws_kms_key.this.xks_key_id == "bb8562717f809024"
    error_message = "The key store and external key IDs must reach the key."
  }

  assert {
    condition     = aws_kms_key.this.enable_key_rotation != true
    error_message = "Automatic rotation must be off for a key in a custom key store."
  }
}

run "alias_name_override" {
  command = plan

  variables {
    alias = { name = "shared/orders" }
  }

  assert {
    condition     = aws_kms_alias.this.name == "alias/shared/orders" && aws_kms_key.this.tags["Name"] == "orders-dev-data"
    error_message = "alias.name must change the alias and leave the Name tag."
  }
}

run "alias_name_prefix" {
  command = plan

  variables {
    alias = { name_prefix = "orders-" }
  }

  assert {
    condition     = aws_kms_alias.this.name_prefix == "alias/orders-"
    error_message = "alias.name_prefix must reach the alias with alias/ added."
  }
}

run "custom_policy_statements" {
  command = plan

  variables {
    key_policy_statements = {
      partner = {
        principals = { AWS = ["arn:aws:iam::444455556666:role/partner-reader"] }
        actions    = ["kms:Decrypt", "kms:DescribeKey"]
        conditions = [
          { test = "StringEquals", variable = "kms:EncryptionContext:tenant", values = ["partner"] },
          { test = "StringEquals", variable = "kms:ViaService", values = ["s3.us-east-1.amazonaws.com"] },
          { test = "Bool", variable = "aws:SecureTransport", values = ["true"] },
        ]
      }
      org = {
        principals = { AWS = ["*"] }
        actions    = ["kms:Decrypt"]
        conditions = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
      }
      deny-external = {
        effect     = "Deny"
        principals = { AWS = ["*"] }
        actions    = ["kms:ScheduleKey*"]
      }
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt"]
        conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:logs:us-east-1:111122223333:*"] }]
      }
    }
  }

  assert {
    condition = jsonencode([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Custom-partner"][0]) == jsonencode({
      Sid       = "Custom-partner"
      Effect    = "Allow"
      Principal = { AWS = ["arn:aws:iam::444455556666:role/partner-reader"] }
      Action    = ["kms:Decrypt", "kms:DescribeKey"]
      Resource  = "*"
      Condition = {
        StringEquals = {
          "kms:EncryptionContext:tenant" = ["partner"]
          "kms:ViaService"               = ["s3.us-east-1.amazonaws.com"]
        }
        Bool = { "aws:SecureTransport" = ["true"] }
      }
    })
    error_message = "Conditions with the same test must share one operator block."
  }

  assert {
    condition = jsonencode([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Custom-org"][0]) == jsonencode({
      Sid       = "Custom-org"
      Effect    = "Allow"
      Principal = { AWS = ["*"] }
      Action    = ["kms:Decrypt"]
      Resource  = "*"
      Condition = { StringEquals = { "aws:PrincipalOrgID" = ["o-a1b2c3d4e5"] } }
    })
    error_message = "An organization statement must be limited to that organization."
  }

  assert {
    condition     = !can([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Custom-deny-external"][0].Condition)
    error_message = "A statement with no conditions must have no Condition element."
  }

  assert {
    condition = (
      length(jsondecode(aws_kms_key_policy.this.policy).Statement) == 5 &&
      jsondecode(aws_kms_key_policy.this.policy).Statement[0].Sid == "EnableRootAccountPermissions"
    )
    error_message = "Custom statements must be added to the account root statement, never replace it."
  }
}

run "grants" {
  command = apply

  variables {
    grants = {
      my-grant = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = ["Encrypt", "Decrypt", "GenerateDataKey"]
        constraints       = { encryption_context_equals = { Department = "Finance" } }
      }
      autoscaling = {
        grantee_principal     = "arn:aws:iam::111122223333:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling"
        operations            = ["Decrypt", "CreateGrant"]
        constraints           = { encryption_context_subset = { Department = "Finance" } }
        retiring_principal    = "arn:aws:iam::111122223333:role/kms-admin"
        retire_on_delete      = true
        grant_creation_tokens = ["token-1"]
      }
    }
  }

  assert {
    condition = (
      aws_kms_grant.this["my-grant"].name == "my-grant" &&
      aws_kms_grant.this["my-grant"].key_id == aws_kms_key.this.key_id &&
      aws_kms_grant.this["my-grant"].operations == toset(["Encrypt", "Decrypt", "GenerateDataKey"]) &&
      one(aws_kms_grant.this["my-grant"].constraints).encryption_context_equals == tomap({ Department = "Finance" }) &&
      aws_kms_grant.this["my-grant"].retire_on_delete == false
    )
    error_message = "The map key must be the grant name, the key ID the module's key, and revoke the default on destroy."
  }

  assert {
    condition = (
      one(aws_kms_grant.this["autoscaling"].constraints).encryption_context_subset == tomap({ Department = "Finance" }) &&
      aws_kms_grant.this["autoscaling"].retiring_principal == "arn:aws:iam::111122223333:role/kms-admin" &&
      aws_kms_grant.this["autoscaling"].retire_on_delete == true &&
      aws_kms_grant.this["autoscaling"].grant_creation_tokens == toset(["token-1"])
    )
    error_message = "Every grant field must reach aws_kms_grant."
  }
}

run "grant_operations_mac" {
  command = plan

  variables {
    key_usage = "GENERATE_VERIFY_MAC"
    key_spec  = "HMAC_256"
    grants = {
      signer = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = ["GenerateMac", "VerifyMac"]
      }
    }
  }

  assert {
    condition     = aws_kms_grant.this["signer"].operations == toset(["GenerateMac", "VerifyMac"])
    error_message = "HMAC keys must accept the MAC grant operations."
  }
}

run "replicas" {
  command = apply

  variables {
    multi_region = true
    tags         = { Team = "payments" }
    service_principals = {
      sns = {
        service         = "sns.amazonaws.com"
        actions         = ["kms:Decrypt"]
        source_accounts = ["111122223333"]
      }
    }
    key_policy_statements = {
      everywhere = {
        principals = { AWS = ["444455556666"] }
        actions    = ["kms:Decrypt"]
      }
      primary-only = {
        principals       = { AWS = ["444455556666"] }
        actions          = ["kms:Encrypt"]
        include_replicas = false
      }
    }
    replicas = {
      dr = {
        region = "us-west-2"
        tags   = { Role = "failover", Name = "ignored" }
      }
      eu = {
        region                             = "eu-west-1"
        description                        = "EU copy"
        enabled                            = false
        deletion_window_in_days            = 7
        bypass_policy_lockout_safety_check = true
        service_principals = {
          events = {
            service     = "events.amazonaws.com"
            actions     = ["kms:GenerateDataKey", "kms:CreateGrant"]
            source_arns = ["arn:aws:events:eu-west-1:111122223333:rule/orders"]
          }
        }
      }
    }
    grants = {
      dr-reader = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-dr"
        operations        = ["Decrypt"]
        replica           = "dr"
      }
    }
  }

  assert {
    condition = (
      aws_kms_replica_key.this["dr"].region == "us-west-2" &&
      aws_kms_replica_key.this["dr"].primary_key_arn == aws_kms_key.this.arn &&
      aws_kms_replica_key.this["dr"].description == "KMS key orders-dev-data" &&
      aws_kms_replica_key.this["dr"].enabled == true &&
      aws_kms_replica_key.this["dr"].deletion_window_in_days == 30 &&
      aws_kms_replica_key.this["dr"].bypass_policy_lockout_safety_check == false
    )
    error_message = "A replica with only a region must use the secure defaults."
  }

  assert {
    condition = aws_kms_replica_key.this["dr"].tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-data-dr"
      ManagedBy   = "Terraform"
      Team        = "payments"
      Role        = "failover"
    })
    error_message = "Replica tags must merge both tag maps, with the governance tags winning."
  }

  assert {
    condition = (
      aws_kms_replica_key.this["eu"].description == "EU copy" &&
      aws_kms_replica_key.this["eu"].enabled == false &&
      aws_kms_replica_key.this["eu"].deletion_window_in_days == 7 &&
      aws_kms_replica_key.this["eu"].bypass_policy_lockout_safety_check == true
    )
    error_message = "Every replica field must reach aws_kms_replica_key."
  }

  assert {
    condition = (
      aws_kms_alias.replica["dr"].name == "alias/orders-dev-data" && aws_kms_alias.replica["dr"].region == "us-west-2" &&
      aws_kms_alias.replica["eu"].name == "alias/orders-dev-data" && aws_kms_alias.replica["eu"].region == "eu-west-1"
    )
    error_message = "Each replica Region must have the primary's alias name."
  }

  assert {
    condition = (
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s.Sid] == ["EnableRootAccountPermissions", "Service-sns", "Custom-everywhere", "Custom-primary-only"] &&
      [for s in jsondecode(aws_kms_replica_key.this["dr"].policy).Statement : s.Sid] == ["EnableRootAccountPermissions", "Service-sns", "Custom-everywhere"] &&
      [for s in jsondecode(aws_kms_replica_key.this["eu"].policy).Statement : s.Sid] == ["EnableRootAccountPermissions", "Service-events", "Service-events-CreateGrant", "Custom-everywhere"]
    )
    error_message = "Null service_principals must reuse the primary's, a map must replace them, and include_replicas = false must keep a statement off replicas."
  }

  assert {
    condition = alltrue([
      for replica in values(aws_kms_replica_key.this) : jsonencode([for s in jsondecode(replica.policy).Statement : s if s.Sid == "Custom-everywhere"][0]) == jsonencode([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Custom-everywhere"][0])
    ])
    error_message = "Another account must get the same access on each replica as on the primary."
  }

  assert {
    condition = (
      aws_kms_grant.this["dr-reader"].region == "us-west-2" &&
      aws_kms_grant.this["dr-reader"].key_id == aws_kms_replica_key.this["dr"].key_id
    )
    error_message = "grants[*].replica must put the grant on that replica, in its Region."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                               = null
    description                        = null
    key_usage                          = null
    key_spec                           = null
    multi_region                       = true
    rotation                           = { enabled = null, period_in_days = null }
    deletion_window_in_days            = null
    enabled                            = null
    custom_key_store_id                = null
    xks_key_id                         = null
    bypass_policy_lockout_safety_check = null
    create_timeout                     = null
    alias                              = { name = null, name_prefix = null }
    administrator_arns                 = null
    key_user_arns                      = null
    decrypt_only_arns                  = null
    grant_user_arns                    = null
    service_principals                 = null
    aws_services                       = null
    key_policy_statements              = null
    grants = {
      reader = {
        grantee_principal     = "arn:aws:iam::111122223333:role/orders-api"
        operations            = ["Decrypt"]
        constraints           = null
        retiring_principal    = null
        retire_on_delete      = null
        grant_creation_tokens = null
        replica               = null
      }
    }
    replicas = {
      dr = {
        region                             = "us-west-2"
        description                        = null
        enabled                            = null
        deletion_window_in_days            = null
        bypass_policy_lockout_safety_check = null
        tags                               = null
        service_principals                 = null
      }
    }
  }

  assert {
    condition = (
      aws_kms_key.this.description == "KMS key orders-dev-data" &&
      aws_kms_key.this.enable_key_rotation == true &&
      aws_kms_key.this.rotation_period_in_days == 365 &&
      aws_kms_key.this.deletion_window_in_days == 30 &&
      aws_kms_key.this.is_enabled == true &&
      aws_kms_key.this.bypass_policy_lockout_safety_check == false &&
      aws_kms_alias.this.name == "alias/orders-dev-data"
    )
    error_message = "A null input must behave like an input that is not set."
  }

  assert {
    condition = (
      aws_kms_replica_key.this["dr"].enabled == true &&
      aws_kms_replica_key.this["dr"].deletion_window_in_days == 30 &&
      aws_kms_replica_key.this["dr"].bypass_policy_lockout_safety_check == false
    )
    error_message = "A null replica field must use the secure default."
  }

  assert {
    condition     = length(aws_kms_grant.this["reader"].constraints) == 0 && aws_kms_grant.this["reader"].retire_on_delete == false
    error_message = "Null grant fields must leave the grant unconstrained and revoked on destroy."
  }
}

run "china_partition" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  variables {
    administrator_arns = ["arn:aws-cn:iam::111122223333:role/kms-admin"]
  }

  assert {
    condition     = jsondecode(aws_kms_key_policy.this.policy).Statement[0].Principal.AWS == "arn:aws-cn:iam::111122223333:root"
    error_message = "The account root ARN must use the partition of the provider."
  }
}

run "aws_services_defaults" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["sns", "events", "delivery.logs", "logs", "s3.ap-east-1.amazonaws.com", "ec2.amazonaws.com.cn", "sns.amazonaws.com"] }
    }
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-app"][0].Principal.Service == ["sns.amazonaws.com", "events.amazonaws.com", "delivery.logs.amazonaws.com", "logs.us-east-1.amazonaws.com", "s3.ap-east-1.amazonaws.com", "ec2.amazonaws.com.cn"]
    error_message = "Short names must be completed, logs must get the Region, full principals must stay, and a service must appear once."
  }

  assert {
    condition = (
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-app"][0].Effect == "Allow" &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-app"][0].Action == ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey*", "kms:ReEncrypt*"] &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-app"][0].Resource == ["*"] &&
      !can([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-app"][0].Condition)
    )
    error_message = "Only services is required: the actions for encrypting and decrypting, this key, and no condition."
  }

  assert {
    condition     = length(jsondecode(aws_kms_key_policy.this.policy).Statement) == 2
    error_message = "One entry must make one statement."
  }
}

run "aws_services_wildcards_and_conditions" {
  command = plan

  variables {
    aws_services = {
      any = { services = ["sns"], actions = ["*"] }
      kms = { services = ["sns"], actions = ["kms:*", "kms:Generate*", "kms:CreateGrant"], resources = ["*", "arn:aws:kms:*:111122223333:key/*"] }
      limited = {
        services = ["s3"]
        conditions = [
          { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
          { test = "StringEquals", variable = "aws:SourceOrgID", values = ["o-a1b2c3d4e5"] },
          { test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3:::orders-*"] },
        ]
      }
    }
    service_principals = {
      limited = { service = "sns.amazonaws.com", actions = ["kms:Decrypt"], source_accounts = ["111122223333"] }
    }
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-any"][0].Action == ["*"] && [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-kms"][0].Action == ["kms:*", "kms:Generate*", "kms:CreateGrant"]
    error_message = "Wildcards and kms:CreateGrant must reach the policy as written."
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-kms"][0].Resource == ["*", "arn:aws:kms:*:111122223333:key/*"]
    error_message = "Resources must reach the policy as written."
  }

  assert {
    condition = (
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-limited"][0].Condition.StringEquals["aws:SourceAccount"] == ["111122223333"] &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-limited"][0].Condition.StringEquals["aws:SourceOrgID"] == ["o-a1b2c3d4e5"] &&
      [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-limited"][0].Condition.ArnLike["aws:SourceArn"] == ["arn:aws:s3:::orders-*"]
    )
    error_message = "Every condition must reach the policy, also two with the same test."
  }

  assert {
    condition     = length(distinct(jsondecode(aws_kms_key_policy.this.policy).Statement[*].Sid)) == 5
    error_message = "The same label in service_principals must not give the same Sid."
  }
}

run "aws_services_replicas" {
  command = apply

  variables {
    multi_region = true
    aws_services = {
      everywhere   = { services = ["logs", "sns"] }
      primary-only = { services = ["s3"], include_replicas = false }
    }
    replicas = { dr = { region = "us-west-2", service_principals = {} } }
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-everywhere"][0].Principal.Service == ["logs.us-east-1.amazonaws.com", "sns.amazonaws.com"] && length(jsondecode(aws_kms_key_policy.this.policy).Statement) == 3
    error_message = "The primary key must have both entries, with its own Region for logs."
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_replica_key.this["dr"].policy).Statement : s if s.Sid == "AwsService-everywhere"][0].Principal.Service == ["logs.us-west-2.amazonaws.com", "sns.amazonaws.com"]
    error_message = "logs on a replica must be the principal of the Region of the replica."
  }

  assert {
    condition     = length(jsondecode(aws_kms_replica_key.this["dr"].policy).Statement) == 2
    error_message = "include_replicas = false must keep the entry off the replica."
  }
}

run "aws_services_null_fields" {
  command = plan

  variables {
    aws_services = { app = { services = ["sns"], actions = null, resources = null, conditions = null, include_replicas = null } }
  }

  assert {
    condition     = length([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-app"][0].Action) == 5 && [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-app"][0].Resource == ["*"] && !can([for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-app"][0].Condition)
    error_message = "A null field must behave like a field that is not set."
  }
}

run "aws_services_china" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    aws_services = { app = { services = ["logs", "sns"] } }
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "AwsService-app"][0].Principal.Service == ["logs.cn-north-1.amazonaws.com.cn", "sns.amazonaws.com"]
    error_message = "In China logs must have the ending of the partition."
  }
}

run "aws_services_bad_key_fails" {
  command = plan

  variables {
    aws_services = {
      "my app" = { services = ["sns"] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_no_services_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = [] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_star_service_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["*"] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_upper_case_service_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["SNS"] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_misspelled_principal_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["sns.amazonaws.con"] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_wrong_domain_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["sns.amazon.com"] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_no_actions_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["sns"], actions = [] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_other_service_action_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["sns"], actions = ["s3:GetObject"] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_no_resources_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["sns"], resources = [] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_other_service_resource_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["sns"], resources = ["arn:aws:s3:::orders"] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_empty_condition_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["sns"], conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [] }] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_bad_condition_test_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["sns"], conditions = [{ test = "", variable = "aws:SourceAccount", values = ["111122223333"] }] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_bad_condition_variable_fails" {
  command = plan

  variables {
    aws_services = {
      app = { services = ["sns"], conditions = [{ test = "StringEquals", variable = "SourceAccount", values = ["111122223333"] }] }
    }
  }

  expect_failures = [var.aws_services]
}

run "aws_services_duplicate_condition_fails" {
  command = plan

  variables {
    aws_services = {
      app = {
        services = ["sns"]
        conditions = [
          { test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] },
          { test = "StringEquals", variable = "aws:sourceaccount", values = ["444455556666"] },
        ]
      }
    }
  }

  expect_failures = [var.aws_services]
}

run "options_on" {
  command   = apply
  state_key = "on_off"

  variables {
    multi_region       = true
    administrator_arns = ["arn:aws:iam::111122223333:role/kms-admin"]
    replicas           = { dr = { region = "us-west-2" } }
    aws_services       = { app = { services = ["sns"] } }
    key_policy_statements = {
      partner = { principals = { AWS = ["444455556666"] }, actions = ["kms:Decrypt"] }
    }
    grants = {
      reader = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = ["Decrypt"]
      }
    }
  }

  assert {
    condition     = length(aws_kms_replica_key.this) == 1 && length(aws_kms_grant.this) == 1 && length(jsondecode(aws_kms_key_policy.this.policy).Statement) == 4
    error_message = "The replica, the grant, the administrator statement, the statement for a service and the statement for another account must exist."
  }
}

run "options_off_again" {
  command   = apply
  state_key = "on_off"

  variables {
    multi_region = true
  }

  assert {
    condition     = length(aws_kms_replica_key.this) == 0 && length(aws_kms_alias.replica) == 0 && length(aws_kms_grant.this) == 0
    error_message = "Removing the inputs must remove the replica, its alias and the grant."
  }

  assert {
    condition     = length(jsondecode(aws_kms_key_policy.this.policy).Statement) == 1 && aws_kms_key.this.arn == run.options_on.arn
    error_message = "The policy must return to the default and the key must stay the same."
  }
}

run "window_6_fails" {
  command = plan

  variables {
    deletion_window_in_days = 6
  }

  expect_failures = [var.deletion_window_in_days]
}

run "window_31_fails" {
  command = plan

  variables {
    deletion_window_in_days = 31
  }

  expect_failures = [var.deletion_window_in_days]
}

run "rotation_89_fails" {
  command = plan

  variables {
    rotation = {
      period_in_days = 89
    }
  }

  expect_failures = [var.rotation]
}

run "rotation_2561_fails" {
  command = plan

  variables {
    rotation = {
      period_in_days = 2561
    }
  }

  expect_failures = [var.rotation]
}

run "environment_qa_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "alias_invalid_character_fails" {
  command = plan

  variables {
    name = "my.app"
  }

  expect_failures = [var.name]
}

run "alias_too_long_fails" {
  command = plan

  variables {
    name = format("%0240d", 0)
  }

  expect_failures = [var.name]
}

run "alias_aws_prefix_fails" {
  command = plan

  variables {
    application = "aws/orders"
  }

  expect_failures = [var.name]
}

run "description_too_long_fails" {
  command = plan

  variables {
    description = format("%8193s", "x")
  }

  expect_failures = [var.description]
}

run "key_usage_invalid_fails" {
  command = plan

  variables {
    key_usage = "ENCAPSULATE_DECAPSULATE"
  }

  expect_failures = [var.key_usage]
}

run "key_spec_invalid_fails" {
  command = plan

  variables {
    key_spec = "ML_KEM_768"
  }

  expect_failures = [var.key_spec]
}

run "pair_symmetric_default_sign_verify_fails" {
  command = plan

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "SYMMETRIC_DEFAULT"
  }

  expect_failures = [var.key_spec]
}

run "pair_rsa_2048_mac_fails" {
  command = plan

  variables {
    key_usage = "GENERATE_VERIFY_MAC"
    key_spec  = "RSA_2048"
  }

  expect_failures = [var.key_spec]
}

run "pair_hmac_256_encrypt_decrypt_fails" {
  command = plan

  variables {
    key_usage = "ENCRYPT_DECRYPT"
    key_spec  = "HMAC_256"
  }

  expect_failures = [var.key_spec]
}

run "pair_ecc_nist_p256_encrypt_decrypt_fails" {
  command = plan

  variables {
    key_usage = "ENCRYPT_DECRYPT"
    key_spec  = "ECC_NIST_P256"
  }

  expect_failures = [var.key_spec]
}

run "pair_ecc_nist_p256_mac_fails" {
  command = plan

  variables {
    key_usage = "GENERATE_VERIFY_MAC"
    key_spec  = "ECC_NIST_P256"
  }

  expect_failures = [var.key_spec]
}

run "pair_ml_dsa_44_encrypt_decrypt_fails" {
  command = plan

  variables {
    key_usage = "ENCRYPT_DECRYPT"
    key_spec  = "ML_DSA_44"
  }

  expect_failures = [var.key_spec]
}

run "pair_ecc_secg_p256k1_key_agreement_fails" {
  command = plan

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "ECC_SECG_P256K1"
  }

  expect_failures = [var.key_spec]
}

run "pair_ecc_nist_edwards25519_key_agreement_fails" {
  command = plan

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "ECC_NIST_EDWARDS25519"
  }

  expect_failures = [var.key_spec]
}

run "pair_rsa_2048_key_agreement_fails" {
  command = plan

  variables {
    key_usage = "KEY_AGREEMENT"
    key_spec  = "RSA_2048"
  }

  expect_failures = [var.key_spec]
}

run "administrator_user_arn_fails" {
  command = plan

  variables {
    administrator_arns = ["arn:aws:iam::111122223333:user/alice"]
  }

  expect_failures = [var.administrator_arns]
}

run "key_user_wrong_service_arn_fails" {
  command = plan

  variables {
    key_user_arns = {
      topic = "arn:aws:sns:us-east-1:111122223333:orders"
    }
  }

  expect_failures = [var.key_user_arns]
}

run "decrypt_only_malformed_arn_fails" {
  command = plan

  variables {
    decrypt_only_arns = {
      reader = "orders-reader"
    }
  }

  expect_failures = [var.decrypt_only_arns]
}

run "grant_user_malformed_arn_fails" {
  command = plan

  variables {
    grant_user_arns = {
      ebs = "arn:aws:iam::111122223333:role/"
    }
  }

  expect_failures = [var.grant_user_arns]
}

run "other_account_arn_fails" {
  command = plan

  variables {
    key_user_arns = {
      partner = "arn:aws:iam::000000000000:role/partner"
    }
  }

  expect_failures = [aws_kms_key_policy.this]
}

run "wrong_partition_arn_fails" {
  command = plan

  variables {
    administrator_arns = ["arn:aws-cn:iam::111122223333:role/kms-admin"]
  }

  expect_failures = [aws_kms_key_policy.this]
}

run "service_principal_grant_operations" {
  command = apply

  variables {
    multi_region = true
    service_principals = {
      fargate = {
        service            = "fargate.amazonaws.com"
        actions            = ["kms:GenerateDataKeyWithoutPlaintext", "kms:CreateGrant"]
        encryption_context = { "aws:ecs:clusterAccount" = "111122223333", "aws:ecs:clusterName" = "orders-dev-main" }
        grant_operations   = ["Decrypt"]
      }
    }
    replicas = {
      dr = { region = "us-west-2" }
    }
  }

  assert {
    condition = [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : jsonencode(s.Condition) if s.Sid == "Service-fargate-CreateGrant"][0] == jsonencode({
      "ForAllValues:StringEquals" = { "kms:GrantOperations" = ["Decrypt"] }
      StringEquals                = { "kms:EncryptionContext:aws:ecs:clusterAccount" = ["111122223333"], "kms:EncryptionContext:aws:ecs:clusterName" = ["orders-dev-main"] }
    })
    error_message = "grant_operations must limit the grant like the AWS policy for Fargate, without kms:GrantIsForAWSResource."
  }

  assert {
    condition     = [for s in jsondecode(aws_kms_replica_key.this["dr"].policy).Statement : s if s.Sid == "Service-fargate-CreateGrant"] == [for s in jsondecode(aws_kms_key_policy.this.policy).Statement : s if s.Sid == "Service-fargate-CreateGrant"]
    error_message = "A replica takes the same statement."
  }
}

run "service_principal_grant_operations_without_grant_fails" {
  command = plan

  variables {
    service_principals = {
      fargate = { service = "fargate.amazonaws.com", actions = ["kms:Decrypt"], source_accounts = ["111122223333"], grant_operations = ["Decrypt"] }
    }
  }

  expect_failures = [var.service_principals]
}

run "service_principal_grant_operations_value_fails" {
  command = plan

  variables {
    service_principals = {
      fargate = { service = "fargate.amazonaws.com", actions = ["kms:CreateGrant"], source_accounts = ["111122223333"], grant_operations = ["CreateGrant"] }
    }
  }

  expect_failures = [var.service_principals]
}

run "replica_grant_operations_fails" {
  command = plan

  variables {
    multi_region = true
    replicas = {
      dr = {
        region = "us-west-2"
        service_principals = {
          fargate = { service = "fargate.amazonaws.com", actions = ["kms:CreateGrant"], source_accounts = ["111122223333"], grant_operations = ["*"] }
        }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "service_principal_no_condition_fails" {
  command = plan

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

  variables {
    key_usage = "SIGN_VERIFY"
    key_spec  = "ECC_NIST_P256"
    rotation = {
      enabled = true
    }
  }

  expect_failures = [var.rotation]
}

run "service_principal_kms_star_fails" {
  command = plan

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

run "service_principal_admin_action_fails" {
  command = plan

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

run "key_store_bad_id_fails" {
  command = plan

  variables {
    custom_key_store_id = "store-1"
  }

  expect_failures = [var.custom_key_store_id]
}

run "key_store_asymmetric_fails" {
  command = plan

  variables {
    custom_key_store_id = "cks-1234567890abcdef0"
    key_spec            = "RSA_2048"
  }

  expect_failures = [var.custom_key_store_id]
}

run "key_store_multi_region_fails" {
  command = plan

  variables {
    custom_key_store_id = "cks-1234567890abcdef0"
    multi_region        = true
  }

  expect_failures = [var.custom_key_store_id]
}

run "key_store_rotation_fails" {
  command = plan

  variables {
    custom_key_store_id = "cks-1234567890abcdef0"
    rotation            = { enabled = true }
  }

  expect_failures = [var.rotation]
}

run "xks_without_key_store_fails" {
  command = plan

  variables {
    xks_key_id = "bb8562717f809024"
  }

  expect_failures = [var.xks_key_id]
}

run "xks_bad_id_fails" {
  command = plan

  variables {
    custom_key_store_id = "cks-1234567890abcdef0"
    xks_key_id          = "bad id"
  }

  expect_failures = [var.xks_key_id]
}

run "create_timeout_fails" {
  command = plan

  variables {
    create_timeout = "soon"
  }

  expect_failures = [var.create_timeout]
}

run "alias_both_fails" {
  command = plan

  variables {
    alias = { name = "a", name_prefix = "b" }
  }

  expect_failures = [var.alias]
}

run "alias_with_alias_prefix_fails" {
  command = plan

  variables {
    alias = { name = "alias/orders" }
  }

  expect_failures = [var.alias]
}

run "alias_reserved_fails" {
  command = plan

  variables {
    alias = { name = "aws/orders" }
  }

  expect_failures = [var.alias]
}

run "alias_prefix_too_long_fails" {
  command = plan

  variables {
    alias = { name_prefix = join("", [for i in range(225) : "a"]) }
  }

  expect_failures = [var.alias]
}

run "statement_bad_key_fails" {
  command = plan

  variables {
    key_policy_statements = {
      "has space" = {
        principals = { AWS = ["444455556666"] }
        actions    = ["kms:Decrypt"]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_bad_effect_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["444455556666"] }
        actions    = ["kms:Decrypt"]
        effect     = "Maybe"
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_bad_principal_type_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { Federated = ["accounts.google.com"] }
        actions    = ["kms:Decrypt"]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_empty_principals_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = [] }
        actions    = ["kms:Decrypt"]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_bad_principal_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["arn:aws:iam::444455556666:role/*"] }
        actions    = ["kms:Decrypt"]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_bad_service_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { Service = ["example.com"] }
        actions    = ["kms:Decrypt"]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_service_without_source" {
  command = plan

  variables {
    key_policy_statements = {
      archive = {
        principals = { Service = ["ses.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "Bool", variable = "aws:PrincipalIsAWSService", values = ["true"] }]
      }
    }
  }

  assert {
    condition     = one([for statement in jsondecode(aws_kms_key_policy.this.policy).Statement : statement.Condition if statement.Sid == "Custom-archive"]) == { Bool = { "aws:PrincipalIsAWSService" = ["true"] } }
    error_message = "A service without a source condition needs the visible aws:PrincipalIsAWSService."
  }
}

run "statement_service_without_source_false_fails" {
  command = plan

  variables {
    key_policy_statements = {
      archive = {
        principals = { Service = ["ses.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "Bool", variable = "aws:PrincipalIsAWSService", values = ["false"] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_service_without_source_not_fails" {
  command = plan

  variables {
    key_policy_statements = {
      archive = {
        principals = { Service = ["ses.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "BoolIfExists", variable = "aws:PrincipalIsAWSService", values = ["true"] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_allow_wildcard_action_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["444455556666"] }
        actions    = ["kms:*"]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_other_service_action_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["444455556666"] }
        actions    = ["s3:GetObject"]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_no_actions_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["444455556666"] }
        actions    = []
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_duplicate_condition_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["444455556666"] }
        actions    = ["kms:Decrypt"]
        conditions = [
          { test = "StringEquals", variable = "kms:ViaService", values = ["a"] },
          { test = "StringEquals", variable = "kms:viaservice", values = ["b"] },
        ]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_empty_condition_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["444455556666"] }
        actions    = ["kms:Decrypt"]
        conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = [] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_public_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["*"] }
        actions    = ["kms:Decrypt"]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_public_unrelated_condition_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["*"] }
        actions    = ["kms:Decrypt"]
        conditions = [{ test = "Bool", variable = "aws:SecureTransport", values = ["true"] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_public_negated_condition_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["*"] }
        actions    = ["kms:Decrypt"]
        conditions = [{ test = "StringNotEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_public_any_org_path_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { AWS = ["*"] }
        actions    = ["kms:Decrypt"]
        conditions = [{ test = "ForAnyValue:StringLike", variable = "aws:PrincipalOrgPaths", values = ["o-*/*"] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_service_no_source_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { Service = ["sns.amazonaws.com"] }
        actions    = ["kms:Decrypt"]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_service_any_source_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { Service = ["sns.amazonaws.com"] }
        actions    = ["kms:Decrypt"]
        conditions = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["*"] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_service_admin_action_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { Service = ["sns.amazonaws.com"] }
        actions    = ["kms:PutKeyPolicy"]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_service_create_grant_fails" {
  command = plan

  variables {
    key_policy_statements = {
      test = {
        principals = { Service = ["sns.amazonaws.com"] }
        actions    = ["kms:CreateGrant"]
        conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "statement_context_on_mac_fails" {
  command = plan

  variables {
    key_usage = "GENERATE_VERIFY_MAC"
    key_spec  = "HMAC_256"
    key_policy_statements = {
      test = {
        principals = { AWS = ["444455556666"] }
        actions    = ["kms:GenerateMac"]
        conditions = [{ test = "StringEquals", variable = "kms:EncryptionContext:a", values = ["b"] }]
      }
    }
  }

  expect_failures = [var.key_policy_statements]
}

run "grant_bad_name_fails" {
  command = plan

  variables {
    grants = {
      "has space" = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = ["Decrypt"]
      }
    }
  }

  expect_failures = [var.grants]
}

run "grant_root_grantee_fails" {
  command = plan

  variables {
    grants = {
      test = {
        grantee_principal = "arn:aws:iam::111122223333:root"
        operations        = ["Decrypt"]
      }
    }
  }

  expect_failures = [var.grants]
}

run "grant_wildcard_grantee_fails" {
  command = plan

  variables {
    grants = {
      test = {
        grantee_principal = "arn:aws:iam::111122223333:role/*"
        operations        = ["Decrypt"]
      }
    }
  }

  expect_failures = [var.grants]
}

run "grant_bad_retiring_principal_fails" {
  command = plan

  variables {
    grants = {
      test = {
        grantee_principal  = "arn:aws:iam::111122223333:role/orders-api"
        operations         = ["Decrypt"]
        retiring_principal = "admin"
      }
    }
  }

  expect_failures = [var.grants]
}

run "grant_no_operations_fails" {
  command = plan

  variables {
    grants = {
      test = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = []
      }
    }
  }

  expect_failures = [var.grants]
}

run "grant_kms_prefixed_operation_fails" {
  command = plan

  variables {
    grants = {
      test = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = ["kms:Decrypt"]
      }
    }
  }

  expect_failures = [var.grants]
}

run "grant_operation_for_other_key_type_fails" {
  command = plan

  variables {
    grants = {
      test = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = ["Sign"]
      }
    }
  }

  expect_failures = [var.grants]
}

run "grant_empty_constraints_fails" {
  command = plan

  variables {
    grants = {
      test = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = ["Decrypt"]
        constraints       = {}
      }
    }
  }

  expect_failures = [var.grants]
}

run "grant_both_constraints_fails" {
  command = plan

  variables {
    grants = {
      test = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = ["Decrypt"]
        constraints = {
          encryption_context_equals = { a = "b" }
          encryption_context_subset = { a = "b" }
        }
      }
    }
  }

  expect_failures = [var.grants]
}

run "grant_constraints_on_mac_fails" {
  command = plan

  variables {
    key_usage = "GENERATE_VERIFY_MAC"
    key_spec  = "HMAC_256"
    grants = {
      test = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = ["GenerateMac"]
        constraints       = { encryption_context_equals = { a = "b" } }
      }
    }
  }

  expect_failures = [var.grants]
}

run "grant_unknown_replica_fails" {
  command = plan

  variables {
    grants = {
      test = {
        grantee_principal = "arn:aws:iam::111122223333:role/orders-api"
        operations        = ["Decrypt"]
        replica           = "dr"
      }
    }
  }

  expect_failures = [var.grants]
}

run "replicas_without_multi_region_fails" {
  command = plan

  variables {
    multi_region = false

    replicas = {
      dr = {
        region = "us-west-2"
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_reserved_key_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      primary = {
        region = "us-west-2"
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_same_region_twice_fails" {
  command = plan

  variables {
    multi_region = true
    replicas = {
      a = { region = "us-west-2" }
      b = { region = "us-west-2" }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_bad_region_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region = "west"
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_window_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region                  = "us-west-2"
        deletion_window_in_days = 31
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_description_too_long_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region      = "us-west-2"
        description = format("%8193s", "a")
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_name_too_long_fails" {
  command = plan

  variables {
    multi_region = true
    name         = join("", [for i in range(239) : "a"])
    replicas = {
      failover = {
        region = "us-west-2"
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_service_bad_service_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region = "us-west-2"
        service_principals = {
          sns = {
            service         = "example.com"
            actions         = ["kms:Decrypt"]
            source_accounts = ["111122223333"]
          }
        }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_service_wildcard_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region = "us-west-2"
        service_principals = {
          sns = {
            service         = "sns.amazonaws.com"
            actions         = ["kms:Create*"]
            source_accounts = ["111122223333"]
          }
        }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_service_lowercase_creategrant_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region = "us-west-2"
        service_principals = {
          sns = {
            service         = "sns.amazonaws.com"
            actions         = ["kms:creategrant"]
            source_accounts = ["111122223333"]
          }
        }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_service_admin_action_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region = "us-west-2"
        service_principals = {
          sns = {
            service         = "sns.amazonaws.com"
            actions         = ["kms:PutKeyPolicy"]
            source_accounts = ["111122223333"]
          }
        }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_service_bad_account_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region = "us-west-2"
        service_principals = {
          sns = {
            service         = "sns.amazonaws.com"
            actions         = ["kms:Decrypt"]
            source_accounts = ["123"]
          }
        }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_service_bad_source_arn_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region = "us-west-2"
        service_principals = {
          sns = {
            service     = "sns.amazonaws.com"
            actions     = ["kms:Decrypt"]
            source_arns = ["not-an-arn"]
          }
        }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_service_no_condition_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region = "us-west-2"
        service_principals = {
          sns = {
            service = "sns.amazonaws.com"
            actions = ["kms:Decrypt"]

          }
        }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_service_context_on_asymmetric_fails" {
  command = plan

  variables {
    multi_region = true
    key_spec     = "RSA_2048"
    replicas = {
      dr = {
        region = "us-west-2"
        service_principals = {
          sns = {
            service            = "sns.amazonaws.com"
            actions            = ["kms:Decrypt"]
            encryption_context = { a = "b" }
          }
        }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_primary_region_fails" {
  command = plan

  variables {
    multi_region = true

    replicas = {
      dr = {
        region = "us-east-1"
      }
    }
  }

  expect_failures = [aws_kms_replica_key.this["dr"]]
}

run "tags_too_many_fails" {
  command = plan

  variables {
    tags = { for i in range(47) : "tag-${i}" => "x" }
  }

  expect_failures = [var.tags]
}

run "tags_reserved_prefix_fails" {
  command = plan

  variables {
    tags = { "AWS:team" = "payments" }
  }

  expect_failures = [var.tags]
}

run "application_empty_fails" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "replicas_tags_reserved_prefix_fails" {
  command = plan

  variables {
    multi_region = true
    replicas = {
      dr = {
        region = "us-west-2"
        tags   = { "aws:team" = "payments" }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "replicas_tags_too_many_fails" {
  command = plan

  variables {
    multi_region = true
    tags         = { for i in range(40) : "tag-${i}" => "x" }
    replicas = {
      dr = {
        region = "us-west-2"
        tags   = { for i in range(10) : "replica-tag-${i}" => "x" }
      }
    }
  }

  expect_failures = [var.replicas]
}

run "alarms_off" {
  command = plan

  variables {
    name = "data"
  }

  assert {
    condition     = length(local.alarms) == 0 && length(output.alarm_arns) == 0
    error_message = "Alarms must be off by default."
  }
}

run "alarms_requests" {
  command = apply

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", thresholds = { requests = 5000 } }
  }

  assert {
    condition     = join(",", keys(output.alarm_arns)) == "requests" && local.alarms["requests"].threshold == 5000 && local.alarms["requests"].comparison_operator == "GreaterThanOrEqualToThreshold" && local.alarms["requests"].treat_missing_data == "notBreaching"
    error_message = "The alarm must exist with the threshold."
  }

  assert {
    condition     = local.alarms["requests"].metric_queries.q1.expression == "SELECT SUM(SuccessfulRequest) FROM \"AWS/KMS\" WHERE KeyArn = '${output.arn}'"
    error_message = "The alarm must watch only this key."
  }
}

run "alarms_first_plan" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { requests = 5000 } }
  }

  assert {
    condition     = keys(local.alarms) == ["requests"]
    error_message = "The first plan must work before the key exists."
  }
}

run "alarms_disabled" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["requests"], thresholds = { requests = 5000 } }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "disabled must win."
  }
}

run "alarms_without_threshold" {
  command = plan

  variables {
    alarms = { create = true }
  }

  expect_failures = [var.alarms]
}

run "alarms_bad_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { x = 1 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_zero_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { requests = 0 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_threshold_without_create" {
  command = plan

  variables {
    alarms = { thresholds = { requests = 5000 } }
  }

  assert {
    condition     = length(local.alarms) == 0
    error_message = "A threshold alone must not turn the alarm on."
  }
}
