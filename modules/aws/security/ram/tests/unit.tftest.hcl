variables {
  application = "shop"
  environment = "dev"
  name        = "net"
}

mock_provider "aws" {
  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_ram_resource_share" {
    defaults = { arn = "arn:aws:ram:eu-west-1:111122223333:resource-share/1" }
  }

  mock_resource "aws_ram_permission" {
    defaults = { arn = "arn:aws:ram:eu-west-1:111122223333:permission/own" }
  }
}

run "defaults" {
  command = plan

  assert {
    condition     = length(aws_ram_resource_share.this) + length(aws_ram_resource_share_associations_exclusive.this) + length(aws_ram_permission.this) + length(aws_ram_sharing_with_organization.this) + length(aws_ram_resource_share_accepter.this) == 0 && length(output.share_arns) == 0
    error_message = "Nothing may be shared by default."
  }
}

run "environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "application_empty" {
  command = plan

  variables {
    application = ""
  }

  expect_failures = [var.application]
}

run "application_space" {
  command = plan

  variables {
    application = "my shop"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "name_space" {
  command = plan

  variables {
    name = "my shop"
  }

  expect_failures = [var.name]
}

run "name_at_limit" {
  command = plan

  variables {
    name = replace(format("%182s", ""), " ", "x")
  }

  assert {
    condition     = length(local.rendered_name) == 191
    error_message = "191 characters must be accepted."
  }
}

run "name_too_long" {
  command = plan

  variables {
    name = replace(format("%183s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "tags_merge" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
    tags   = { Team = "sec", Name = "other" }
  }

  assert {
    condition     = aws_ram_resource_share.this["s"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-net-s", ManagedBy = "Terraform", Team = "sec" })
    error_message = "Caller tags must be kept and governance tags must win."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
    tags   = { for i in range(46) : "key${i}" => replace(format("%256s", ""), " ", "v") }
  }

  assert {
    condition     = length(aws_ram_resource_share.this["s"].tags) == 50
    error_message = "46 caller tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
    tags   = { for i in range(47) : "key${i}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
    tags   = { "bad*key" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_key" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
    tags   = { (replace(format("%129s", ""), " ", "k")) = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
    tags   = { "AWS:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
    tags   = { a = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.tags]
}

run "tags_null_value" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
    tags   = { a = null }
  }

  expect_failures = [var.tags]
}

run "environment_staging" {
  command = plan

  variables {
    environment = "staging"
    shares      = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
  }

  assert {
    condition     = aws_ram_resource_share.this["s"].name == "shop-staging-net-s" && !aws_ram_resource_share.this["s"].allow_external_principals
    error_message = "The environment must only change the name."
  }
}

run "environment_prod" {
  command = plan

  variables {
    environment = "prod"
    shares      = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
  }

  assert {
    condition     = aws_ram_resource_share.this["s"].name == "shop-prod-net-s" && !aws_ram_resource_share.this["s"].allow_external_principals
    error_message = "The environment must only change the name."
  }
}

run "share_minimal" {
  command = apply

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
  }

  assert {
    condition     = aws_ram_resource_share.this["s"].name == "shop-dev-net-s" && !aws_ram_resource_share.this["s"].allow_external_principals && !aws_ram_resource_share.this["s"].resource_share_configuration[0].retain_sharing_on_account_leave_organization
    error_message = "A share must stay inside the organization."
  }

  assert {
    condition     = aws_ram_resource_share_associations_exclusive.this["s"].resource_share_arn == "arn:aws:ram:eu-west-1:111122223333:resource-share/1" && aws_ram_resource_share_associations_exclusive.this["s"].resource_arns == toset(["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"]) && aws_ram_resource_share_associations_exclusive.this["s"].principals == toset(["444455556666"]) && aws_ram_resource_share_associations_exclusive.this["s"].sources == null
    error_message = "The share must hold exactly the given resource and account."
  }

  assert {
    condition     = output.share_arns == tomap({ s = "arn:aws:ram:eu-west-1:111122223333:resource-share/1" })
    error_message = "The output must give the ARN by key."
  }
}

run "share_every_principal" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1", "arn:aws:backup:eu-west-1:111122223333:backup-vault:v"], share_with = ["444455556666", "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5", "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-11111111", "arn:aws:iam::444455556666:role/app", "arn:aws:iam::444455556666:user/jane"] } }
  }

  assert {
    condition     = length(aws_ram_resource_share_associations_exclusive.this["s"].principals) == 5 && length(aws_ram_resource_share_associations_exclusive.this["s"].resource_arns) == 2
    error_message = "Accounts, the organization, OUs, roles and users must be accepted."
  }
}

run "share_outside" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"], allow_outside_organization = true, keep_access_after_leaving = true } }
  }

  assert {
    condition     = aws_ram_resource_share.this["s"].allow_external_principals && aws_ram_resource_share.this["s"].resource_share_configuration[0].retain_sharing_on_account_leave_organization
    error_message = "Sharing outside must be possible when asked."
  }
}

run "share_service" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:acm-pca:eu-west-1:111122223333:certificate-authority/1"], share_with = ["pca-connector-ad.amazonaws.com"], service_source_accounts = ["444455556666"] } }
  }

  assert {
    condition     = aws_ram_resource_share_associations_exclusive.this["s"].principals == toset(["pca-connector-ad.amazonaws.com"]) && aws_ram_resource_share_associations_exclusive.this["s"].sources == toset(["444455556666"])
    error_message = "A service must be limited to the given accounts."
  }
}

run "share_other_region" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:us-west-2:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"], region = "us-west-2" } }
  }

  assert {
    condition     = aws_ram_resource_share.this["s"].region == "us-west-2" && aws_ram_resource_share_associations_exclusive.this["s"].region == "us-west-2"
    error_message = "The share must be in its Region."
  }
}

run "share_global" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:networkmanager::111122223333:core-network/core-network-1"], share_with = ["444455556666"], region = "us-east-1" } }
  }

  assert {
    condition     = aws_ram_resource_share.this["s"].region == "us-east-1"
    error_message = "A global resource must be shared from us-east-1."
  }
}

run "share_ipam_pool" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2::111122223333:ipam-pool/ipam-pool-1"], share_with = ["444455556666"] } }
  }

  assert {
    condition     = length(aws_ram_resource_share.this) == 1
    error_message = "An IPAM pool has no Region in its ARN and must be accepted."
  }
}

run "china" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  variables {
    shares = { s = { resource_arns = ["arn:aws-cn:ec2:cn-north-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"], permissions = ["AWSRAMDefaultPermissionTransitGateway"] }, g = { resource_arns = ["arn:aws-cn:networkmanager::111122223333:core-network/c"], share_with = ["444455556666"] } }
  }

  assert {
    condition     = aws_ram_resource_share.this["s"].permission_arns == toset(["arn:aws-cn:ram::aws:permission/AWSRAMDefaultPermissionTransitGateway"])
    error_message = "The permission ARN must use the partition."
  }
}

run "shares_null_entry" {
  command = plan

  variables {
    shares = { s = null }
  }

  expect_failures = [var.shares]
}

run "shares_bad_key" {
  command = plan

  variables {
    shares = { S = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_no_resources" {
  command = plan

  variables {
    shares = { s = { resource_arns = [], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_nobody" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = [] } }
  }

  expect_failures = [var.shares]
}

run "shares_not_an_arn" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["tgw-1"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_cannot_share_bucket" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:s3:::b"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_cannot_share_queue" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:sqs:eu-west-1:111122223333:q"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_cannot_share_topic" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:sns:eu-west-1:111122223333:t"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_cannot_share_lambda" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:lambda:eu-west-1:111122223333:function:f"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_cannot_share_ecr" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ecr:eu-west-1:111122223333:repository/r"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_cannot_share_secret" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:secretsmanager:eu-west-1:111122223333:secret:s"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_cannot_share_table" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/t"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_cannot_share_logs" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:logs:eu-west-1:111122223333:log-group:l"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_cannot_share_role" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:iam::111122223333:role/r"], share_with = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "share_s3_access_grants" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:s3:eu-west-1:111122223333:access-grants/default"], share_with = ["444455556666"] } }
  }

  assert {
    condition     = length(aws_ram_resource_share.this) == 1
    error_message = "S3 Access Grants must be accepted."
  }
}

run "shares_principal_short_account" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["123"] } }
  }

  expect_failures = [var.shares]
}

run "shares_principal_bad_org" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["o-a1b2c3d4e5"] } }
  }

  expect_failures = [var.shares]
}

run "shares_principal_group" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["arn:aws:iam::444455556666:group/g"] } }
  }

  expect_failures = [var.shares]
}

run "shares_mixed_service" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666", "pca-connector-ad.amazonaws.com"] } }
  }

  expect_failures = [var.shares]
}

run "shares_sources_without_service" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"], service_source_accounts = ["444455556666"] } }
  }

  expect_failures = [var.shares]
}

run "shares_bad_source" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["pca-connector-ad.amazonaws.com"], service_source_accounts = ["1"] } }
  }

  expect_failures = [var.shares]
}

run "shares_outside_subnet" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-1"], share_with = ["444455556666"], allow_outside_organization = true } }
  }

  expect_failures = [var.shares]
}

run "shares_outside_security_group" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:security-group/sg-1"], share_with = ["444455556666"], allow_outside_organization = true } }
  }

  expect_failures = [var.shares]
}

run "shares_outside_explorer" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:resource-explorer-2:eu-west-1:111122223333:view/v/1"], share_with = ["444455556666"], allow_outside_organization = true } }
  }

  expect_failures = [var.shares]
}

run "shares_outside_bedrock" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:bedrock:eu-west-1:111122223333:custom-model/m/1"], share_with = ["444455556666"], allow_outside_organization = true } }
  }

  expect_failures = [var.shares]
}

run "subnet_inside" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-1"], share_with = ["444455556666"] } }
  }

  assert {
    condition     = length(aws_ram_resource_share.this) == 1
    error_message = "A subnet must be accepted inside the organization."
  }
}

run "shares_keep_access_inside" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"], keep_access_after_leaving = true } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_subnet" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-1"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_tgw" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_aurora" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:rds:eu-west-1:111122223333:cluster:c"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_glue" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:glue:eu-west-1:111122223333:table/d/t"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_resolver_rule" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:route53resolver:eu-west-1:111122223333:resolver-rule/r"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_unknown_permission" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"], permissions = ["read"] } }
  }

  expect_failures = [var.shares]
}

run "shares_bad_region" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"], region = "Ireland" } }
  }

  expect_failures = [var.shares]
}

run "shares_own_region" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"], region = "eu-west-1" } }
  }

  expect_failures = [aws_ram_resource_share.this["s"]]
}

run "shares_wrong_region" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:us-west-2:111122223333:transit-gateway/tgw-1"], share_with = ["444455556666"] } }
  }

  expect_failures = [aws_ram_resource_share.this["s"]]
}

run "shares_global_elsewhere" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:networkmanager::111122223333:core-network/c"], share_with = ["444455556666"] } }
  }

  expect_failures = [aws_ram_resource_share.this["s"]]
}

run "shares_too_few_permissions" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1", "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-1"], share_with = ["444455556666"], permissions = ["AWSRAMDefaultPermissionSubnet"] } }
  }

  expect_failures = [aws_ram_resource_share.this["s"]]
}

run "managed_permissions" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-1", "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-1", "arn:aws:ec2:eu-west-1:111122223333:subnet/subnet-12"], share_with = ["444455556666"], permissions = ["AWSRAMDefaultPermissionSubnet", "arn:aws:ram::aws:permission/AWSRAMDefaultPermissionTransitGateway"] } }
  }

  assert {
    condition     = aws_ram_resource_share.this["s"].permission_arns == toset(["arn:aws:ram::aws:permission/AWSRAMDefaultPermissionSubnet", "arn:aws:ram::aws:permission/AWSRAMDefaultPermissionTransitGateway"]) && length(aws_ram_permission.this) == 0
    error_message = "AWS permissions must be accepted by name and by ARN."
  }
}

run "own_permission" {
  command = apply

  variables {
    permissions = { use-key = { resource_type = "kms:Key", actions = ["kms:Decrypt", "kms:DescribeKey"], conditions = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }, { test = "StringEquals", variable = "aws:PrincipalTag/Team", values = ["a", "b"] }, { test = "Bool", variable = "aws:SecureTransport", values = ["true"] }] } }
    shares      = { a = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["use-key"] }, b = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/12"], share_with = ["777788889999"], permissions = ["use-key"] }, c = { resource_arns = ["arn:aws:kms:us-west-2:111122223333:key/1"], share_with = ["444455556666"], permissions = ["use-key"], region = "us-west-2" } }
  }

  assert {
    condition     = keys(aws_ram_permission.this) == ["use-key/default", "use-key/us-west-2"] && aws_ram_permission.this["use-key/us-west-2"].region == "us-west-2" && aws_ram_permission.this["use-key/default"].resource_type == "kms:Key"
    error_message = "A permission must exist once in each Region that uses it."
  }

  assert {
    condition     = jsondecode(aws_ram_permission.this["use-key/default"].policy_template) == { Effect = "Allow", Action = ["kms:Decrypt", "kms:DescribeKey"], Condition = { StringEquals = { "aws:PrincipalOrgID" = ["o-a1b2c3d4e5"], "aws:PrincipalTag/Team" = ["a", "b"] }, Bool = { "aws:SecureTransport" = ["true"] } } }
    error_message = "Every action and condition must reach the permission."
  }

  assert {
    condition     = length(aws_ram_permission.this["use-key/default"].name) == 26 && startswith(aws_ram_permission.this["use-key/default"].name, "shop-dev-net-use-key-") && aws_ram_permission.this["use-key/default"].tags["Name"] == "shop-dev-net-use-key" && length(aws_ram_permission.this["use-key/default"].tags) == 4
    error_message = "The name must end in a hash, and the tags must be complete."
  }

  assert {
    condition     = aws_ram_resource_share.this["a"].permission_arns == toset(["arn:aws:ram:eu-west-1:111122223333:permission/own"]) && aws_ram_resource_share.this["c"].permission_arns == toset(["arn:aws:ram:eu-west-1:111122223333:permission/own"])
    error_message = "The shares must use the permission."
  }
}

run "permission_version_1" {
  state_key = "version"
  command   = apply

  variables {
    permissions = { p = { resource_type = "kms:Key", actions = ["kms:Decrypt", "kms:Encrypt"] } }
    shares      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["p"] } }
  }

  assert {
    condition     = !can(jsondecode(aws_ram_permission.this["p/default"].policy_template).Condition)
    error_message = "Without conditions there must be no Condition element."
  }
}

run "permission_version_2" {
  state_key = "version"
  command   = apply

  variables {
    permissions = { p = { resource_type = "kms:Key", actions = ["kms:Decrypt"] } }
    shares      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["p"] } }
  }

  assert {
    condition     = aws_ram_permission.this["p/default"].name != run.permission_version_1.share_arns["s"] && aws_ram_permission.this["p/default"].name == "shop-dev-net-p-${substr(md5("shop-dev-net-p${jsonencode({ Effect = "Allow", Action = ["kms:Decrypt"] })}"), 0, 5)}"
    error_message = "A changed permission must get a new name, so that the shares take it."
  }
}

run "permission_long_name" {
  command = plan

  variables {
    permissions = { p = { resource_type = "kms:Key", actions = ["kms:Decrypt"] } }
    shares      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["p"] } }
    name        = replace(format("%60s", ""), " ", "x")
  }

  assert {
    condition     = length(aws_ram_permission.this["p/default"].name) == 36
    error_message = "A long name must be cut to 36 characters."
  }
}

run "permissions_bad_type" {
  command = plan

  variables {
    permissions = { p = { resource_type = "key", actions = ["kms:Decrypt"] } }
    shares      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["p"] } }
  }

  expect_failures = [var.permissions]
}

run "permissions_no_actions" {
  command = plan

  variables {
    permissions = { p = { resource_type = "kms:Key", actions = [] } }
    shares      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["p"] } }
  }

  expect_failures = [var.permissions]
}

run "permissions_wildcard" {
  command = plan

  variables {
    permissions = { p = { resource_type = "kms:Key", actions = ["kms:*"] } }
    shares      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["p"] } }
  }

  expect_failures = [var.permissions]
}

run "permissions_empty_condition" {
  command = plan

  variables {
    permissions = { p = { resource_type = "kms:Key", actions = ["kms:Decrypt"], conditions = [{ test = "Bool", variable = "x", values = [] }] } }
    shares      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["p"] } }
  }

  expect_failures = [var.permissions]
}

run "permissions_bad_key" {
  command = plan

  variables {
    permissions = { P = { resource_type = "kms:Key", actions = ["kms:Decrypt"] } }
    shares      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["P"] } }
  }

  expect_failures = [var.permissions]
}

run "permissions_null_entry" {
  command = plan

  variables {
    permissions = { p = null }
    shares      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["p"] } }
  }

  expect_failures = [var.permissions]
}

run "permissions_unused" {
  command = plan

  variables {
    permissions = { p = { resource_type = "kms:Key", actions = ["kms:Decrypt"] } }
  }

  expect_failures = [var.shares]
}

run "accept" {
  command = plan

  variables {
    accept_shares = { hub = "arn:aws:ram:us-west-2:444455556666:resource-share/9" }
  }

  assert {
    condition     = aws_ram_resource_share_accepter.this["hub"].share_arn == "arn:aws:ram:us-west-2:444455556666:resource-share/9" && aws_ram_resource_share_accepter.this["hub"].region == "us-west-2"
    error_message = "The invitation must be accepted in the Region of the share."
  }
}

run "accept_shares_bad_key" {
  command = plan

  variables {
    accept_shares = { HUB = "arn:aws:ram:us-west-2:444455556666:resource-share/9" }
  }

  expect_failures = [var.accept_shares]
}

run "accept_shares_not_a_share" {
  command = plan

  variables {
    accept_shares = { hub = "arn:aws:ec2:us-west-2:444455556666:subnet/1" }
  }

  expect_failures = [var.accept_shares]
}

run "accept_shares_null_entry" {
  command = plan

  variables {
    accept_shares = { hub = null }
  }

  expect_failures = [var.accept_shares]
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    enable_organization_sharing = true
    accept_shares               = { hub = "arn:aws:ram:us-west-2:444455556666:resource-share/9" }
    permissions                 = { p = { resource_type = "kms:Key", actions = ["kms:Decrypt"] } }
    shares                      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["p"] } }
  }

  assert {
    condition     = length(aws_ram_resource_share.this) + length(aws_ram_resource_share_associations_exclusive.this) + length(aws_ram_permission.this) + length(aws_ram_sharing_with_organization.this) + length(aws_ram_resource_share_accepter.this) == 5
    error_message = "Every resource must exist."
  }
}

run "all_off" {
  state_key = "toggle"
  command   = apply

  assert {
    condition     = length(aws_ram_resource_share.this) + length(aws_ram_resource_share_associations_exclusive.this) + length(aws_ram_permission.this) + length(aws_ram_sharing_with_organization.this) + length(aws_ram_resource_share_accepter.this) == 0
    error_message = "Everything must go away."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags                        = null
    enable_organization_sharing = null
    shares                      = null
    permissions                 = null
    accept_shares               = null
  }

  assert {
    condition     = length(aws_ram_resource_share.this) + length(aws_ram_resource_share_associations_exclusive.this) + length(aws_ram_permission.this) + length(aws_ram_sharing_with_organization.this) + length(aws_ram_resource_share_accepter.this) == 0
    error_message = "Null must behave like not set."
  }
}

run "null_fields" {
  command = plan

  variables {
    permissions = { p = { resource_type = "kms:Key", actions = ["kms:Decrypt"], conditions = null } }
    shares      = { s = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1"], share_with = ["444455556666"], permissions = ["p"] }, n = { resource_arns = ["arn:aws:kms:eu-west-1:111122223333:key/12"], share_with = ["444455556666"], permissions = null, allow_outside_organization = null, keep_access_after_leaving = null, service_source_accounts = null, region = null } }
  }

  assert {
    condition     = !aws_ram_resource_share.this["n"].allow_external_principals && aws_ram_resource_share_associations_exclusive.this["n"].sources == null
    error_message = "Null fields must behave like not set."
  }
}

run "shares_outside_training_plan" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:sagemaker:eu-west-1:111122223333:training-plan/p"], share_with = ["444455556666"], allow_outside_organization = true } }
  }

  expect_failures = [var.shares]
}

run "shares_outside_oracle" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:odb:eu-west-1:111122223333:odb-network/n"], share_with = ["444455556666"], allow_outside_organization = true } }
  }

  expect_failures = [var.shares]
}

run "shares_outside_outpost" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:outposts:eu-west-1:111122223333:outpost/op-1"], share_with = ["444455556666"], allow_outside_organization = true } }
  }

  expect_failures = [var.shares]
}

run "shares_outside_outposts_s3" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:s3-outposts:eu-west-1:111122223333:outpost/op-1/bucket/b"], share_with = ["444455556666"], allow_outside_organization = true } }
  }

  expect_failures = [var.shares]
}

run "shares_outside_app_registry" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:servicecatalog:eu-west-1:111122223333:/applications/a"], share_with = ["444455556666"], allow_outside_organization = true } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_multicast" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:ec2:eu-west-1:111122223333:transit-gateway-multicast-domain/m"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_training_plan" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:sagemaker:eu-west-1:111122223333:training-plan/p"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_resource_catalog" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:sagemaker:eu-west-1:111122223333:sagemaker-catalog/c"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_private_domain" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:apigateway:eu-west-1:111122223333:/domainnames/a+b"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_dashboards" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:bcm-dashboards::111122223333:dashboard/d"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_billing_view" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:billing::111122223333:billingview/b"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_connection" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:codeconnections:eu-west-1:111122223333:connection/c"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_datazone" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:datazone:eu-west-1:111122223333:domain/d"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_oracle" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:odb:eu-west-1:111122223333:odb-network/n"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_outpost" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:outposts:eu-west-1:111122223333:outpost/op-1"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_explorer" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:resource-explorer-2:eu-west-1:111122223333:view/v/1"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_resource_group" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:resource-groups:eu-west-1:111122223333:group/g"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_outposts_s3" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:s3-outposts:eu-west-1:111122223333:outpost/op-1/bucket/b"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_app_registry" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:servicecatalog:eu-west-1:111122223333:/applications/a"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_phone" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:sms-voice:eu-west-1:111122223333:pool/p"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_lattice" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:vpc-lattice:eu-west-1:111122223333:service/s"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_vpc_origin" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:cloudfront::111122223333:vpcorigin/v"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_role_for_license" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:license-manager:eu-west-1:111122223333:license-configuration:lic-1"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  expect_failures = [var.shares]
}

run "shares_vpc_origin_elsewhere" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:cloudfront::111122223333:vpcorigin/v"], share_with = ["444455556666"] } }
  }

  expect_failures = [aws_ram_resource_share.this["s"]]
}

run "role_for_allowed_types" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:sagemaker:eu-west-1:111122223333:hub/h", "arn:aws:ec2:eu-west-1:111122223333:security-group/sg-1", "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/g"], share_with = ["arn:aws:iam::444455556666:role/app"] } }
  }

  assert {
    condition     = length(aws_ram_resource_share.this) == 1
    error_message = "Types that AWS shares with roles must be accepted."
  }
}

run "shares_arc_cluster_elsewhere" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:route53-recovery-control::111122223333:cluster/c"], share_with = ["444455556666"] } }
  }

  expect_failures = [aws_ram_resource_share.this["s"]]
}

run "shares_global_resolver_elsewhere" {
  command = plan

  variables {
    shares = { s = { resource_arns = ["arn:aws:route53globalresolver::111122223333:dns-view/v"], share_with = ["444455556666"] } }
  }

  expect_failures = [aws_ram_resource_share.this["s"]]
}

run "alerts_off" {
  command = plan

  variables {
    name = "net"
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) + length(aws_cloudwatch_event_target.alert) == 0 && length(output.alert_rule_arns) == 0
    error_message = "No message by default."
  }
}

run "alert_defaults" {
  command = apply

  variables {
    alerts = { failed = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["failed"].name == "shop-dev-net-ram-failed" && aws_cloudwatch_event_rule.alert["failed"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["failed"].state == "ENABLED" && aws_cloudwatch_event_rule.alert["failed"].tags["Name"] == "shop-dev-net-ram-failed" && aws_cloudwatch_event_rule.alert["failed"].tags["ManagedBy"] == "Terraform"
    error_message = "The rule must be on, on the default bus, with its tags."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["failed"].event_pattern) == { source = ["aws.ram"], "detail-type" = ["Resource Sharing State Change"], detail = { event = ["Resource Share Association"], status = ["failed"] } }
    error_message = "Only failed shares must match."
  }

  assert {
    condition     = aws_cloudwatch_event_target.alert["failed"].arn == "arn:aws:sns:us-east-1:111122223333:alerts" && aws_cloudwatch_event_target.alert["failed"].rule == aws_cloudwatch_event_rule.alert["failed"].name && aws_cloudwatch_event_target.alert["failed"].event_bus_name == "default"
    error_message = "The rule must send to the topic."
  }

  assert {
    condition     = output.alert_rule_arns["failed"] == "arn:aws:events:us-east-1:111122223333:rule/mocked"
    error_message = "The ARN must be given out."
  }
}

run "alert_every_change" {
  command = plan

  variables {
    alerts = { failed = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", only_failures = false, region = "us-east-1", enabled = false } }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["failed"].event_pattern) == { source = ["aws.ram"], "detail-type" = ["Resource Sharing State Change"] }
    error_message = "Every change must match."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["failed"].region == "us-east-1" && aws_cloudwatch_event_target.alert["failed"].region == "us-east-1" && aws_cloudwatch_event_rule.alert["failed"].state == "DISABLED"
    error_message = "Rule and target must be in the Region, and paused."
  }
}

run "alert_topic_elsewhere" {
  command = plan

  variables {
    alerts = { failed = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", region = "eu-central-1" } }
  }

  expect_failures = [var.alerts]
}

run "alert_bad_topic" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alert_fifo_topic" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "alert_null_topic" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = null } }
  }

  expect_failures = [var.alerts]
}

run "alert_bad_key" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_null_entry" {
  command = plan

  variables {
    alerts = { a = null }
  }

  expect_failures = [var.alerts]
}

run "alert_long_name" {
  command = plan

  variables {
    name   = join("", [for n in range(54) : "n"])
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  expect_failures = [var.alerts]
}

run "alert_name_at_limit" {
  command = plan

  variables {
    name   = join("", [for n in range(49) : "n"])
    alerts = { a = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert["a"].name) == 64
    error_message = "The longest name must work."
  }
}
