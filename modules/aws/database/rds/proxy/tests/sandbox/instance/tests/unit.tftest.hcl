mock_provider "aws" {}

variables {
  name_prefix        = "proxy-sbx-dev-it"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  secret_arn         = "arn:aws:secretsmanager:us-east-1:111122223333:secret:proxy-sbx-dev-user-AbCdEf"
}

run "mariadb" {
  command = apply

  variables {
    engine = "mariadb"
  }

  assert {
    condition     = output.id == "proxy-sbx-dev-it" && aws_db_instance.this.storage_encrypted && aws_db_instance.this.password == null && aws_secretsmanager_secret_version.this.secret_string == null
    error_message = "The helper must make an instance, and the state must have no password."
  }
}

run "sqlserver" {
  command = apply

  variables {
    engine = "sqlserver-ex"
  }

  assert {
    condition     = aws_db_instance.this.license_model == "license-included" && !aws_db_instance.this.storage_encrypted
    error_message = "SQL Server Express must have its license and no encryption."
  }
}
