run "defaults" {
  override_resource {
    target = aws_db_instance.this
    values = { arn = "arn:aws:rds:us-east-1:111122223333:db:rds-sbx-dev-it", resource_id = "db-ABCDEFGHIJKL01234", engine_version_actual = "17.6" }
  }
}

run "restore" {
  override_resource {
    target = aws_db_instance.this
    values = { arn = "arn:aws:rds:us-east-1:111122223333:db:rds-sbx-dev-it", resource_id = "db-ABCDEFGHIJKL01234", engine_version_actual = "17.6", username = "dbadmin", kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }
}

run "mysql_with_audit" {
  override_resource {
    target = aws_db_instance.this
    values = { arn = "arn:aws:rds:us-east-1:111122223333:db:rds-sbx-dev-it", resource_id = "db-ABCDEFGHIJKL01234", engine_version_actual = "8.4.6" }
  }
}
