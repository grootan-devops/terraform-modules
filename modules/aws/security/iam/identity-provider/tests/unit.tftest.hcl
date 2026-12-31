variables {
  application = "shop"
  environment = "dev"
  name        = "sso"
}

mock_provider "aws" {
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = {
      arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
    }
  }

  mock_resource "aws_iam_saml_provider" {
    defaults = {
      arn = "arn:aws:iam::111122223333:saml-provider/shop-dev-sso-okta"
    }
  }
}

run "oidc_defaults" {
  command = plan

  variables {
    oidc_providers = { github = { url = "https://token.actions.githubusercontent.com" } }
  }

  assert {
    condition     = aws_iam_openid_connect_provider.this["github"].url == "https://token.actions.githubusercontent.com" && aws_iam_openid_connect_provider.this["github"].client_id_list == toset(["sts.amazonaws.com"]) && aws_iam_openid_connect_provider.this["github"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-sso-github", ManagedBy = "Terraform" }) && length(aws_iam_saml_provider.this) == 0
    error_message = "Only the OIDC provider must exist, with the STS audience and its tags."
  }
}

run "saml_defaults" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%963s", ""), " ", "x")}</EntityDescriptor>" } }
  }

  assert {
    condition     = aws_iam_saml_provider.this["okta"].name == "shop-dev-sso-okta" && length(aws_iam_saml_provider.this["okta"].saml_metadata_document) == 1000 && aws_iam_saml_provider.this["okta"].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-sso-okta", ManagedBy = "Terraform" }) && length(aws_iam_openid_connect_provider.this) == 0
    error_message = "Only the SAML provider must exist, with its name, metadata and tags."
  }
}

run "many_providers" {
  command = plan

  variables {
    oidc_providers = {
      github  = { url = "https://token.actions.githubusercontent.com" }
      cluster = { url = "https://oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE", client_ids = ["b", "a"], thumbprints = ["9e99a48a9960b14926bb7f3b02e22da2b0ab7280"] }
    }
    saml_providers = {
      okta  = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" }
      entra = { metadata_document = "<EntityDescriptor>${replace(format("%1263s", ""), " ", "x")}</EntityDescriptor>" }
    }
  }

  assert {
    condition     = keys(aws_iam_openid_connect_provider.this) == ["cluster", "github"] && aws_iam_openid_connect_provider.this["cluster"].url == "https://oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE" && aws_iam_openid_connect_provider.this["cluster"].client_id_list == toset(["a", "b"]) && aws_iam_openid_connect_provider.this["cluster"].thumbprint_list == tolist(["9e99a48a9960b14926bb7f3b02e22da2b0ab7280"])
    error_message = "Each OIDC entry must keep its own fields."
  }

  assert {
    condition     = aws_iam_saml_provider.this["entra"].name == "shop-dev-sso-entra" && length(aws_iam_saml_provider.this["entra"].saml_metadata_document) == 1300 && length(aws_iam_saml_provider.this["okta"].saml_metadata_document) == 1200
    error_message = "Each SAML entry must keep its own name and metadata."
  }
}

run "same_label_in_both" {
  command = plan

  variables {
    oidc_providers = { main = { url = "https://token.actions.githubusercontent.com" } }
    saml_providers = { main = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.this) == 1 && length(aws_iam_saml_provider.this) == 1
    error_message = "A label may be used in both maps."
  }
}

run "oidc_limits" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://${replace(format("%247s", ""), " ", "a")}", client_ids = [for i in range(100) : format("%0255d", i)], thumbprints = [for i in range(5) : format("%040x", i)] } }
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.this["x"].client_id_list) == 100 && length(aws_iam_openid_connect_provider.this["x"].thumbprint_list) == 5 && length(aws_iam_openid_connect_provider.this["x"].url) == 255
    error_message = "The highest values must be accepted."
  }
}

run "name_at_limit" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    name           = replace(format("%114s", ""), " ", "x")
  }

  assert {
    condition     = length(aws_iam_saml_provider.this["okta"].name) == 128 && endswith(aws_iam_saml_provider.this["okta"].name, "x-okta")
    error_message = "128 characters must not be shortened."
  }
}

run "name_shortened" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    name           = replace(format("%115s", ""), " ", "x")
  }

  assert {
    condition     = aws_iam_saml_provider.this["okta"].name == "${substr("shop-dev-${replace(format("%115s", ""), " ", "x")}-okta", 0, 122)}-${substr(md5("shop-dev-${replace(format("%115s", ""), " ", "x")}-okta"), 0, 5)}"
    error_message = "A longer name must be cut to 122 characters plus a hash."
  }
}

run "name_tag_at_limit" {
  command = plan

  variables {
    name           = replace(format("%182s", ""), " ", "x")
    oidc_providers = { (replace(format("%64s", ""), " ", "k")) = { url = "https://token.actions.githubusercontent.com" } }
  }

  assert {
    condition     = length(one(values(aws_iam_openid_connect_provider.this)).tags["Name"]) == 256
    error_message = "The longest name and label must fit the Name tag."
  }
}

run "tags_merge" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    tags           = { Team = "payments", Name = "other" }
  }

  assert {
    condition     = aws_iam_saml_provider.this["okta"].tags["Team"] == "payments" && aws_iam_saml_provider.this["okta"].tags["Name"] == "shop-dev-sso-okta" && length(aws_iam_saml_provider.this["okta"].tags) == 5
    error_message = "Caller tags must be kept and governance tags must win."
  }
}

run "tags_reach_oidc" {
  command = plan

  variables {
    oidc_providers = { github = { url = "https://token.actions.githubusercontent.com" } }
    tags           = { Team = "payments" }
  }

  assert {
    condition     = aws_iam_openid_connect_provider.this["github"].tags["Team"] == "payments"
    error_message = "Caller tags must reach the OIDC provider."
  }
}

run "tags_at_limit" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    tags           = { for i in range(46) : "key${i}" => "value" }
  }

  assert {
    condition     = length(aws_iam_saml_provider.this["okta"].tags) == 50
    error_message = "46 caller tags must be accepted."
  }
}

run "tags_too_many" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    tags           = { for i in range(47) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_key" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    tags           = { "bad*key" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    tags           = { "AWS:owner" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_case_duplicate" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    tags           = { team = "a", Team = "b" }
  }

  expect_failures = [var.tags]
}

run "tags_governance_case" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    tags           = { managedby = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_long_value" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    tags           = { Team = replace(format("%257s", ""), " ", "v") }
  }

  expect_failures = [var.tags]
}

run "nothing_set" {
  command = plan

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_null_url" {
  command = plan

  variables {
    oidc_providers = { x = { url = null } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_http" {
  command = plan

  variables {
    oidc_providers = { x = { url = "http://example.com" } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_query" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://example.com?x=1" } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_fragment" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://example.com#x" } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_port" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://example.com:8443" } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_url_too_long" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://${replace(format("%248s", ""), " ", "a")}" } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_no_client_ids" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://token.actions.githubusercontent.com", client_ids = [] } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_too_many_client_ids" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://token.actions.githubusercontent.com", client_ids = [for i in range(101) : "c${i}"] } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_empty_client_id" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://token.actions.githubusercontent.com", client_ids = [""] } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_long_client_id" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://token.actions.githubusercontent.com", client_ids = [replace(format("%256s", ""), " ", "a")] } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_null_client_id" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://token.actions.githubusercontent.com", client_ids = [null] } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_bad_thumbprint" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://token.actions.githubusercontent.com", thumbprints = ["ABC"] } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_null_thumbprint" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://token.actions.githubusercontent.com", thumbprints = [null] } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_too_many_thumbprints" {
  command = plan

  variables {
    oidc_providers = { x = { url = "https://token.actions.githubusercontent.com", thumbprints = [for i in range(6) : format("%040x", i)] } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_null_entry" {
  command = plan

  variables {
    oidc_providers = { x = null }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_bad_key" {
  command = plan

  variables {
    oidc_providers = { GitHub = { url = "https://token.actions.githubusercontent.com" } }
  }

  expect_failures = [var.oidc_providers]
}

run "oidc_providers_url_twice" {
  command = plan

  variables {
    oidc_providers = { a = { url = "https://token.actions.githubusercontent.com" }, b = { url = "https://Token.actions.githubusercontent.com/" } }
  }

  expect_failures = [var.oidc_providers]
}

run "saml_providers_null_document" {
  command = plan

  variables {
    saml_providers = { x = { metadata_document = null } }
  }

  expect_failures = [var.saml_providers]
}

run "saml_providers_not_metadata" {
  command = plan

  variables {
    saml_providers = { x = { metadata_document = replace(format("%1200s", ""), " ", "x") } }
  }

  expect_failures = [var.saml_providers]
}

run "saml_providers_too_short" {
  command = plan

  variables {
    saml_providers = { x = { metadata_document = "<EntityDescriptor>${replace(format("%962s", ""), " ", "x")}</EntityDescriptor>" } }
  }

  expect_failures = [var.saml_providers]
}

run "saml_providers_null_entry" {
  command = plan

  variables {
    saml_providers = { x = null }
  }

  expect_failures = [var.saml_providers]
}

run "saml_providers_bad_key" {
  command = plan

  variables {
    saml_providers = { Okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
  }

  expect_failures = [var.saml_providers]
}

run "application_empty" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    application    = ""
  }

  expect_failures = [var.application]
}

run "application_comma" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    application    = "a,b"
  }

  expect_failures = [var.application]
}

run "application_at_sign" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    application    = "a@b"
  }

  expect_failures = [var.application]
}

run "name_empty" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    name           = ""
  }

  expect_failures = [var.name]
}

run "name_comma" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    name           = "a,b"
  }

  expect_failures = [var.name]
}

run "name_at_sign" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    name           = "a@b"
  }

  expect_failures = [var.name]
}

run "environment_unknown" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    environment    = "production"
  }

  expect_failures = [var.environment]
}

run "name_rendered_too_long" {
  command = plan

  variables {
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
    name           = replace(format("%183s", ""), " ", "x")
  }

  expect_failures = [var.name]
}

run "all_on" {
  state_key = "toggle"
  command   = apply

  variables {
    oidc_providers = { github = { url = "https://token.actions.githubusercontent.com" } }
    saml_providers = { okta = { metadata_document = "<EntityDescriptor>${replace(format("%1163s", ""), " ", "x")}</EntityDescriptor>" } }
  }

  assert {
    condition     = output.oidc_provider_arns == tomap({ github = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com" }) && output.saml_provider_arns == tomap({ okta = "arn:aws:iam::111122223333:saml-provider/shop-dev-sso-okta" })
    error_message = "The outputs must give each ARN by label."
  }
}

run "saml_removed" {
  state_key = "toggle"
  command   = apply

  variables {
    oidc_providers = { github = { url = "https://token.actions.githubusercontent.com" } }
  }

  assert {
    condition     = length(aws_iam_saml_provider.this) == 0 && length(aws_iam_openid_connect_provider.this) == 1 && length(output.saml_provider_arns) == 0
    error_message = "Removing an entry must remove only that provider."
  }
}

run "null_inputs" {
  command = plan

  variables {
    tags           = null
    saml_providers = null
    oidc_providers = { x = { url = "https://token.actions.githubusercontent.com", client_ids = null, thumbprints = null } }
  }

  assert {
    condition     = aws_iam_openid_connect_provider.this["x"].client_id_list == toset(["sts.amazonaws.com"]) && length(aws_iam_openid_connect_provider.this["x"].tags) == 4
    error_message = "Null must mean the default."
  }
}
