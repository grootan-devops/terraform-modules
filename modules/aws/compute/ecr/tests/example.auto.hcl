override_resource {
  target = module.docker_hub_login.aws_secretsmanager_secret.this
  values = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:ecr-pullthroughcache/docker-hub-AbCdEf" }
}
