override_resource {
  target = aws_secretsmanager_secret_version.keys
  values = { version_id = "0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f" }
}
