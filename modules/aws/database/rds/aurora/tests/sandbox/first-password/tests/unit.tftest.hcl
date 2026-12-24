mock_provider "aws" {
  mock_resource "aws_secretsmanager_secret_version" {
    defaults = { secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:sandbox-AbCdEf" }
  }
}

run "stores_a_password" {
  command = apply

  variables {
    secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:sandbox-AbCdEf"
  }

  assert {
    condition     = aws_secretsmanager_secret_version.first.secret_id == var.secret_arn && aws_secretsmanager_secret_version.first.secret_string_wo_version == 1 && output.arn == var.secret_arn
    error_message = "The secret must get its first value."
  }
}
