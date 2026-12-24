provider "aws" {
  region = "us-east-1"
}

variables {
  application         = "docdb-sbx"
  environment         = "dev"
  name                = "it"
  engine_version      = "8.0.3"
  instance_class      = "db.serverless"
  serverless          = { min_capacity = 0.5, max_capacity = 2 }
  instances           = { a = {} }
  deletion_protection = false
  final_snapshot      = false
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../network/vpc"
  }

  variables {
    cidr_block = "10.92.0.0/16"
    encryption = "aws_key"
    subnets    = { data = { type = "isolated", cidr_blocks = { us-east-1a = "10.92.0.0/24", us-east-1b = "10.92.1.0/24" } } }
  }
}

run "setup_security_group" {
  state_key = "security_group"

  module {
    source = "../../network/security-group"
  }

  variables {
    description = "DocumentDB sandbox test"
    vpc_id      = run.setup_vpc.id
    ingress     = { vpc = { cidr_ipv4 = "10.92.0.0/16", from_port = 27017 } }
  }
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    name                    = "key"
    deletion_window_in_days = 7
  }
}

run "setup_secret" {
  state_key = "secret"

  module {
    source = "../rds/instance/tests/sandbox/secret"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
  }
}

run "cluster" {
  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["data"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    master_user        = { name = "root1", secret_arn = run.setup_secret.arn }
    logs               = { create = true }
    alarms             = { create = true }
    snapshots          = ["first"]
  }

  assert {
    condition     = output.endpoint != "" && length(output.snapshot_arns) == 1 && length(output.alarm_arns) == 5
    error_message = "AWS must accept the cluster, its parameters, the logs, a snapshot and the alarms."
  }
}

run "no_change" {
  command = plan

  variables {
    subnet_ids         = run.setup_vpc.subnet_ids["data"]
    security_group_ids = [run.setup_security_group.id]
    encryption         = "aws_key"
    master_user        = { name = "root1", secret_arn = run.setup_secret.arn }
    logs               = { create = true }
    alarms             = { create = true }
    snapshots          = ["first"]
  }

  assert {
    condition     = output.id == run.cluster.id
    error_message = "A second plan must keep the cluster."
  }
}
