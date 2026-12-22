variables {
  application = "shop"
  environment = "dev"
  name        = "worker"
}

mock_provider "aws" {
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = {
      id  = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
      arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
    }
  }

  mock_resource "aws_iam_saml_provider" {
    defaults = {
      id  = "arn:aws:iam::111122223333:saml-provider/shop-dev-worker"
      arn = "arn:aws:iam::111122223333:saml-provider/shop-dev-worker"
    }
  }
}

run "oidc_defaults" {
  command = plan

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com" }
  }

  assert {
    condition     = aws_iam_openid_connect_provider.this[0].url == "https://token.actions.githubusercontent.com" && aws_iam_openid_connect_provider.this[0].client_id_list == toset(["sts.amazonaws.com"]) && aws_iam_openid_connect_provider.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-worker", ManagedBy = "Terraform" }) && length(aws_iam_saml_provider.this) == 0
    error_message = "Only the OIDC provider must exist, with the STS audience and the tags."
  }
}

run "oidc_all_fields" {
  command = plan

  variables {
    oidc = { url = "https://oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE", client_ids = ["b", "a"], thumbprints = ["9e99a48a9960b14926bb7f3b02e22da2b0ab7280"] }
  }

  assert {
    condition     = aws_iam_openid_connect_provider.this[0].url == "https://oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE" && aws_iam_openid_connect_provider.this[0].client_id_list == toset(["a", "b"]) && aws_iam_openid_connect_provider.this[0].thumbprint_list == tolist(["9e99a48a9960b14926bb7f3b02e22da2b0ab7280"])
    error_message = "Every field must reach the provider."
  }
}

run "oidc_limits" {
  command = plan

  variables {
    oidc = { url = "https://${replace(format("%247s", ""), " ", "a")}", client_ids = [for i in range(100) : format("%0255d", i)], thumbprints = [for i in range(5) : format("%040x", i)] }
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.this[0].client_id_list) == 100 && length(aws_iam_openid_connect_provider.this[0].thumbprint_list) == 5 && length(aws_iam_openid_connect_provider.this[0].url) == 255
    error_message = "The highest values must be accepted."
  }
}

run "saml_defaults" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%963s", ""), " ", "x")}</EntityDescriptor>" }
  }

  assert {
    condition     = aws_iam_saml_provider.this[0].name == "shop-dev-worker" && length(aws_iam_saml_provider.this[0].saml_metadata_document) == 1000 && aws_iam_saml_provider.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-worker", ManagedBy = "Terraform" }) && length(aws_iam_openid_connect_provider.this) == 0
    error_message = "Only the SAML provider must exist, with its name, metadata and tags."
  }
}

run "name_at_limit" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    name = replace(format("%119s", ""), " ", "x")
  }

  assert {
    condition     = length(aws_iam_saml_provider.this[0].name) == 128 && endswith(aws_iam_saml_provider.this[0].name, "xxxxxx")
    error_message = "128 characters must not be shortened."
  }
}

run "name_shortened" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    name = replace(format("%120s", ""), " ", "x")
  }

  assert {
    condition     = aws_iam_saml_provider.this[0].name == "${substr("shop-dev-${replace(format("%120s", ""), " ", "x")}", 0, 122)}-${substr(md5("shop-dev-${replace(format("%120s", ""), " ", "x")}"), 0, 5)}"
    error_message = "A longer name must be cut to 122 characters plus a hash."
  }
}

run "tags_merge" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    tags = { Team = "payments", Name = "other" }
  }

  assert {
    condition     = aws_iam_saml_provider.this[0].tags["Team"] == "payments" && aws_iam_saml_provider.this[0].tags["Name"] == "shop-dev-worker" && length(aws_iam_saml_provider.this[0].tags) == 5
    error_message = "Caller tags must be kept and governance tags must win."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    tags = { for i in range(46) : "key${i}" => "value" }
  }

  assert {
    condition     = length(aws_iam_saml_provider.this[0].tags) == 50
    error_message = "46 caller tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    tags = { for i in range(47) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    tags = { "bad*key" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    tags = { "AWS:owner" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_case_duplicate" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    tags = { team = "a", Team = "b" }
  }

  expect_failures = [var.tags]
}

run "tags_governance_case" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    tags = { managedby = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    tags = { Team = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.tags]
}

run "tags_reach_oidc" {
  command = plan

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com" }
    tags = { Team = "payments" }
  }

  assert {
    condition     = aws_iam_openid_connect_provider.this[0].tags["Team"] == "payments"
    error_message = "Caller tags must reach the OIDC provider."
  }
}

run "nothing_set" {
  command = plan

  expect_failures = [var.oidc]
}

run "both_set" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    oidc = { url = "https://token.actions.githubusercontent.com" }
  }

  expect_failures = [var.oidc]
}

run "oidc_null_url" {
  command = plan

  variables {
    oidc = { url = null }
  }

  expect_failures = [var.oidc]
}

run "oidc_http" {
  command = plan

  variables {
    oidc = { url = "http://example.com" }
  }

  expect_failures = [var.oidc]
}

run "oidc_query" {
  command = plan

  variables {
    oidc = { url = "https://example.com?x=1" }
  }

  expect_failures = [var.oidc]
}

run "oidc_fragment" {
  command = plan

  variables {
    oidc = { url = "https://example.com#x" }
  }

  expect_failures = [var.oidc]
}

run "oidc_port" {
  command = plan

  variables {
    oidc = { url = "https://example.com:8443" }
  }

  expect_failures = [var.oidc]
}

run "oidc_url_too_long" {
  command = plan

  variables {
    oidc = { url = "https://${replace(format("%248s", ""), " ", "a")}" }
  }

  expect_failures = [var.oidc]
}

run "oidc_no_client_ids" {
  command = plan

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com", client_ids = [] }
  }

  expect_failures = [var.oidc]
}

run "oidc_too_many_client_ids" {
  command = plan

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com", client_ids = [for i in range(101) : "c${i}"] }
  }

  expect_failures = [var.oidc]
}

run "oidc_empty_client_id" {
  command = plan

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com", client_ids = [""] }
  }

  expect_failures = [var.oidc]
}

run "oidc_long_client_id" {
  command = plan

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com", client_ids = [replace(format("%256s", ""), " ", "a")] }
  }

  expect_failures = [var.oidc]
}

run "oidc_null_client_id" {
  command = plan

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com", client_ids = [null] }
  }

  expect_failures = [var.oidc]
}

run "oidc_bad_thumbprint" {
  command = plan

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com", thumbprints = ["ABC"] }
  }

  expect_failures = [var.oidc]
}

run "oidc_null_thumbprint" {
  command = plan

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com", thumbprints = [null] }
  }

  expect_failures = [var.oidc]
}

run "oidc_too_many_thumbprints" {
  command = plan

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com", thumbprints = [for i in range(6) : format("%040x", i)] }
  }

  expect_failures = [var.oidc]
}

run "saml_null_document" {
  command = plan

  variables {
    saml = { metadata_document = null }
  }

  expect_failures = [var.saml]
}

run "saml_not_metadata" {
  command = plan

  variables {
    saml = { metadata_document = replace(format("%1200s", ""), " ", "x") }
  }

  expect_failures = [var.saml]
}

run "saml_too_short" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%962s", ""), " ", "x")}</EntityDescriptor>" }
  }

  expect_failures = [var.saml]
}

run "application_empty" {
  command = plan

  variables {
    saml        = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    application = ""
  }

  expect_failures = [var.application]
}

run "application_comma" {
  command = plan

  variables {
    saml        = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    application = "a,b"
  }

  expect_failures = [var.application]
}

run "application_at_sign" {
  command = plan

  variables {
    saml        = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    application = "a@b"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    name = ""
  }

  expect_failures = [var.name]
}

run "name_comma" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    name = "a,b"
  }

  expect_failures = [var.name]
}

run "name_at_sign" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    name = "a@b"
  }

  expect_failures = [var.name]
}

run "environment_unknown" {
  command = plan

  variables {
    saml        = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "name_rendered_too_long" {
  command = plan

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
    name = replace(format("%248s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "oidc_applied" {
  state_key = "toggle"
  command   = apply

  variables {
    oidc = { url = "https://token.actions.githubusercontent.com" }
  }

  assert {
    condition     = output.id == "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com" && output.arn == output.id
    error_message = "The outputs must give the OIDC provider."
  }
}

run "saml_applied" {
  state_key = "toggle"
  command   = apply

  variables {
    saml = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
  }

  assert {
    condition     = output.id == "arn:aws:iam::111122223333:saml-provider/shop-dev-worker" && output.arn == output.id && length(aws_iam_openid_connect_provider.this) == 0
    error_message = "Switching to SAML must remove the OIDC provider and give the SAML one."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags = null
    saml = null
    oidc = { url = "https://token.actions.githubusercontent.com", client_ids = null, thumbprints = null }
  }

  assert {
    condition     = aws_iam_openid_connect_provider.this[0].client_id_list == toset(["sts.amazonaws.com"]) && length(aws_iam_openid_connect_provider.this[0].tags) == 4
    error_message = "Null must mean the default."
  }
}
