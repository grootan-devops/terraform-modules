mock_provider "aws" {
  # The association resources check that resource_share_arn is an ARN; a random mock string fails.
  mock_resource "aws_ram_resource_share" {
    defaults = {
      arn = "arn:aws:ram:eu-west-1:111111111111:resource-share/0a1b2c3d-4e5f-6789-abcd-ef0123456789"
      id  = "arn:aws:ram:eu-west-1:111111111111:resource-share/0a1b2c3d-4e5f-6789-abcd-ef0123456789"
    }
  }
}

variables {
  application = "network"
  environment = "dev"
  name        = "shared"
}

# ---------------------------------------------------------------------------
# Baseline (standard 07)
# ---------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = output.name == "network-dev-shared"
    error_message = "Rendered name must be <application>-<environment>-<name>."
  }

  assert {
    condition     = length(aws_ram_resource_share.this) == 0 && length(aws_ram_resource_association.this) == 0 && length(aws_ram_principal_association.this) == 0
    error_message = "No share or association is created by default."
  }

  assert {
    condition     = length(aws_ram_sharing_with_organization.this) == 0 && output.organization_sharing_enabled == false
    error_message = "Organization sharing must be off by default."
  }

  assert {
    condition     = length(aws_ram_resource_share_accepter.this) == 0 && output.invitation_resource_share_arns == {}
    error_message = "No invitation is accepted by default."
  }

  assert {
    condition     = output.share_arns == {} && output.share_ids == {}
    error_message = "Share outputs must be empty maps when no shares are set."
  }
}

run "share_mandatory_tags" {
  command = plan

  variables {
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["222222222222"]
      }
    }
  }

  assert {
    condition = aws_ram_resource_share.this["subnets"].tags == tomap({
      Application = "network"
      Environment = "dev"
      Name        = "network-dev-shared-subnets"
      ManagedBy   = "Terraform"
    })
    error_message = "Each share must carry exactly the four mandatory tags, with Name set to the share name."
  }

  assert {
    condition     = aws_ram_resource_share.this["subnets"].name == "network-dev-shared-subnets"
    error_message = "Share name must be <rendered_name>-<key>."
  }

  assert {
    condition     = aws_ram_resource_share.this["subnets"].allow_external_principals == false && aws_ram_resource_share.this["subnets"].resource_share_configuration[0].retain_sharing_on_account_leave_organization == false
    error_message = "External principals and retain-on-leave must be off by default."
  }
}

run "caller_tags" {
  command = plan

  variables {
    tags = {
      CostCentre = "cc-42"
    }
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["222222222222"]
        tags          = { Purpose = "spoke-subnets" }
      }
    }
  }

  assert {
    condition     = aws_ram_resource_share.this["subnets"].tags["CostCentre"] == "cc-42" && aws_ram_resource_share.this["subnets"].tags["Purpose"] == "spoke-subnets"
    error_message = "Module tags and the share's own tags must be kept."
  }

  assert {
    condition     = length(aws_ram_resource_share.this["subnets"].tags) == 6
    error_message = "Share tags must be caller tags, share tags and the four mandatory tags."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = {
      Name      = "caller-name"
      ManagedBy = "caller"
    }
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["222222222222"]
        tags = {
          Name        = "share-name"
          ManagedBy   = "share"
          Environment = "share-env"
        }
      }
    }
  }

  assert {
    condition = aws_ram_resource_share.this["subnets"].tags == tomap({
      Application = "network"
      Environment = "dev"
      Name        = "network-dev-shared-subnets"
      ManagedBy   = "Terraform"
    })
    error_message = "Mandatory tags must win over module and share tags."
  }
}

run "environment_label_rejects_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_label_dev" {
  command = plan

  variables {
    environment = "dev"
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["222222222222"]
      }
    }
  }

  assert {
    condition     = aws_ram_resource_share.this["subnets"].name == "network-dev-shared-subnets" && aws_ram_resource_share.this["subnets"].allow_external_principals == false && length(aws_ram_principal_association.this) == 1
    error_message = "dev plan must use only the caller's values."
  }
}

run "environment_label_prod" {
  command = plan

  variables {
    environment = "prod"
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["222222222222"]
      }
    }
  }

  assert {
    condition     = aws_ram_resource_share.this["subnets"].name == "network-prod-shared-subnets" && aws_ram_resource_share.this["subnets"].tags["Environment"] == "prod"
    error_message = "prod changes only the labels."
  }

  assert {
    condition     = aws_ram_resource_share.this["subnets"].allow_external_principals == false && aws_ram_resource_share.this["subnets"].resource_share_configuration[0].retain_sharing_on_account_leave_organization == false && length(aws_ram_principal_association.this) == 1 && length(aws_ram_resource_association.this) == 1 && length(aws_ram_sharing_with_organization.this) == 0
    error_message = "prod must plan the same settings as dev; environment is a label only."
  }
}

run "long_name" {
  command = plan

  variables {
    application = "abcdefghijklmnopqrstuvwxyz012345"
    environment = "staging"
    name        = "abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz01"
    shares = {
      "subnets-for-the-spoke-accounts" = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["222222222222"]
      }
    }
  }

  expect_failures = [var.shares]
}

# B6 kms_key: not applicable. RAM has no encryption argument, so the module has no kms_key_arn
# input. terraform test cannot assert that a variable is absent.
# B8 alarms and B9 role: not applicable (no metrics for RAM resources; no role created).

run "integration_contracts_iam_role_as_resource" {
  command = plan

  variables {
    shares = {
      roles = {
        resource_arns = ["arn:aws:iam::111111111111:role/app"]
        principals    = ["222222222222"]
      }
    }
  }

  expect_failures = [var.shares]
}

run "integration_contracts_iam_role_as_principal" {
  command = plan

  variables {
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["arn:aws:iam::222222222222:role/app"]
      }
    }
  }

  expect_failures = [var.shares]
}

# ---------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------

run "internal_share" {
  variables {
    shares = {
      subnets = {
        resource_arns = [
          "arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0",
          "arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0fedcba9876543210",
        ]
        principals = [
          "222222222222",
          "arn:aws:organizations::111111111111:ou/o-a1b2c3d4e5/ou-ab12-cdef3456",
        ]
        permission_arns = ["arn:aws:ram::aws:permission/AWSRAMDefaultPermissionSubnet"]
      }
    }
  }

  assert {
    condition     = aws_ram_resource_share.this["subnets"].allow_external_principals == false
    error_message = "An internal share must keep external principals off."
  }

  assert {
    condition = toset(keys(aws_ram_resource_association.this)) == toset([
      "subnets/arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0",
      "subnets/arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0fedcba9876543210",
    ])
    error_message = "One resource association per share and resource ARN, keyed <share key>/<ARN>."
  }

  assert {
    condition = toset(keys(aws_ram_principal_association.this)) == toset([
      "subnets/222222222222",
      "subnets/arn:aws:organizations::111111111111:ou/o-a1b2c3d4e5/ou-ab12-cdef3456",
    ])
    error_message = "One principal association per share and principal, keyed <share key>/<principal>."
  }

  assert {
    condition     = aws_ram_principal_association.this["subnets/222222222222"].resource_share_arn == aws_ram_resource_share.this["subnets"].arn && aws_ram_resource_association.this["subnets/arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"].resource_share_arn == aws_ram_resource_share.this["subnets"].arn
    error_message = "Associations must point at their share."
  }

  assert {
    condition     = contains(aws_ram_resource_share.this["subnets"].permission_arns, "arn:aws:ram::aws:permission/AWSRAMDefaultPermissionSubnet")
    error_message = "permission_arns must be passed through."
  }

  assert {
    condition     = output.share_arns["subnets"] == aws_ram_resource_share.this["subnets"].arn && output.share_ids["subnets"] == aws_ram_resource_share.this["subnets"].id
    error_message = "share_arns and share_ids must map the share key to the share."
  }
}

run "external_share" {
  command = plan

  variables {
    shares = {
      partner = {
        allow_external_principals = true
        resource_arns             = ["arn:aws:route53resolver:eu-west-1:111111111111:resolver-rule/rslvr-rr-0123456789abcdef0"]
        principals                = ["333333333333"]
      }
    }
  }

  assert {
    condition     = aws_ram_resource_share.this["partner"].allow_external_principals == true
    error_message = "allow_external_principals must be an explicit per-share opt-in."
  }

  assert {
    condition     = aws_ram_principal_association.this["partner/333333333333"].principal == "333333333333"
    error_message = "The external account must be associated."
  }
}

run "org_sharing" {
  variables {
    organization = {
      enable_sharing = true
    }
  }

  assert {
    condition     = length(aws_ram_sharing_with_organization.this) == 1 && output.organization_sharing_enabled == true
    error_message = "organization.enable_sharing must create the singleton."
  }

  assert {
    condition     = length(aws_ram_resource_share.this) == 0
    error_message = "Organization sharing must not create a share."
  }
}

run "receiver" {
  variables {
    invitations = {
      network = {
        share_arn = "arn:aws:ram:eu-west-1:111111111111:resource-share/0a1b2c3d-4e5f-6789-abcd-ef0123456789"
      }
    }
  }

  assert {
    condition     = aws_ram_resource_share_accepter.this["network"].share_arn == "arn:aws:ram:eu-west-1:111111111111:resource-share/0a1b2c3d-4e5f-6789-abcd-ef0123456789"
    error_message = "The accepter must accept the given share."
  }

  assert {
    condition     = length(output.invitation_resource_share_arns) == 1 && output.invitation_resource_share_arns["network"] == "arn:aws:ram:eu-west-1:111111111111:resource-share/0a1b2c3d-4e5f-6789-abcd-ef0123456789"
    error_message = "invitation_resource_share_arns must map the invitation key to the share ARN."
  }
}

run "organization_principal" {
  command = plan

  variables {
    shares = {
      org = {
        resource_arns = ["arn:aws:license-manager:eu-west-1:111111111111:license-configuration:lic-0123456789abcdef0123456789abcdef"]
        principals    = ["arn:aws:organizations::111111111111:organization/o-a1b2c3d4e5"]
      }
    }
  }

  assert {
    condition     = length(aws_ram_principal_association.this) == 1
    error_message = "An organization ARN must be accepted as a principal."
  }
}

# ---------------------------------------------------------------------------
# Negative runs: one or more per validation block (standard 08 section 8.9)
# ---------------------------------------------------------------------------

run "invalid_application" {
  command = plan

  variables {
    application = "Network"
  }

  expect_failures = [var.application]
}

run "invalid_name" {
  command = plan

  variables {
    name = "shared-"
  }

  expect_failures = [var.name]
}

run "invalid_tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(43) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

run "invalid_share_tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(30) : "module${i}" => "value" }
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["222222222222"]
        tags          = { for i in range(13) : "share${i}" => "value" }
      }
    }
  }

  expect_failures = [var.shares]
}

run "v1_key_with_space" {
  command = plan

  variables {
    shares = {
      "spoke subnets" = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["222222222222"]
      }
    }
  }

  expect_failures = [var.shares]
}

run "v2_empty_resource_arns" {
  command = plan

  variables {
    shares = {
      subnets = {
        resource_arns = []
        principals    = ["222222222222"]
      }
    }
  }

  expect_failures = [var.shares]
}

run "v2_not_an_arn" {
  command = plan

  variables {
    shares = {
      subnets = {
        resource_arns = ["subnet-0123456789abcdef0"]
        principals    = ["222222222222"]
      }
    }
  }

  expect_failures = [var.shares]
}

run "v3_empty_principals" {
  command = plan

  variables {
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = []
      }
    }
  }

  expect_failures = [var.shares]
}

run "v3_iam_user_principal" {
  command = plan

  variables {
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["arn:aws:iam::222222222222:user/alice"]
      }
    }
  }

  expect_failures = [var.shares]
}

run "v3_malformed_ou_arn" {
  command = plan

  variables {
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["arn:aws:organizations::111111111111:ou/ou-ab12-cdef3456"]
      }
    }
  }

  expect_failures = [var.shares]
}

run "v3_eleven_digit_account" {
  command = plan

  variables {
    shares = {
      subnets = {
        resource_arns = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals    = ["22222222222"]
      }
    }
  }

  expect_failures = [var.shares]
}

run "v4_malformed_permission_arn" {
  command = plan

  variables {
    shares = {
      subnets = {
        resource_arns   = ["arn:aws:ec2:eu-west-1:111111111111:subnet/subnet-0123456789abcdef0"]
        principals      = ["222222222222"]
        permission_arns = ["AWSRAMDefaultPermissionSubnet"]
      }
    }
  }

  expect_failures = [var.shares]
}

run "v6_malformed_invitation_arn" {
  command = plan

  variables {
    invitations = {
      network = {
        share_arn = "arn:aws:ram:eu-west-1:111111111111:resource-share-invitation/0a1b2c3d"
      }
    }
  }

  expect_failures = [var.invitations]
}
