provider "aws" {}

variables {
  application = "apigw-sbx"
  environment = "dev"
  name        = "main"
}

run "own_role" {
  assert {
    condition     = can(regex(":role/apigw-sbx-dev-main-api-gateway-logs-", output.role_arn))
    error_message = "AWS must accept the role: it checks its permissions."
  }
}
