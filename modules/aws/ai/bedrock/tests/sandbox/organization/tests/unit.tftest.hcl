mock_provider "aws" {
  mock_data "aws_organizations_organization" {
    defaults = { id = "o-a1b2c3d4e5" }
  }
}

run "organization" {
  command = apply

  assert {
    condition     = output.id == "o-a1b2c3d4e5"
    error_message = "The helper must give the ID of the organization."
  }
}
