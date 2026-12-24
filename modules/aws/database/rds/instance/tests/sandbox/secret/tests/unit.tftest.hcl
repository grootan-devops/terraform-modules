mock_provider "aws" {
  mock_resource "aws_secretsmanager_secret_version" {
    defaults = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:rds-sbx-dev-it-AbCdEf" }
  }
}

run "helper" {
  command = apply

  variables {
    application = "rds-sbx"
    environment = "dev"
    name        = "it"
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  assert {
    condition     = output.arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:rds-sbx-dev-it-AbCdEf" && aws_secretsmanager_secret.this.name == "rds-sbx-dev-it" && aws_secretsmanager_secret.this.recovery_window_in_days == 0
    error_message = "The helper returns a secret that goes away at once."
  }

  assert {
    condition     = aws_secretsmanager_secret_version.this.secret_string == null && aws_secretsmanager_secret_version.this.secret_string_wo_version == 1
    error_message = "The password must not be in the state."
  }
}
