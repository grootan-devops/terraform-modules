mock_provider "aws" {}

run "stored_content" {
  command = apply

  variables {
    content        = "{}"
    stored_content = "{\"_createdAt\":\"x\"}"
  }

  assert {
    condition     = nonsensitive(aws_appconfig_hosted_configuration_version.this["flags"].content) == "{\"_createdAt\":\"x\"}" && terraform_data.content["flags"].input == sha256("{}")
    error_message = "The state must have the stored content, and the hash of the content in the code."
  }
}
