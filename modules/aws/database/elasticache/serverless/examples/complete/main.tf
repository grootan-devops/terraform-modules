terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Placeholder IDs and ARNs. The key comes from security/kms, the VPC and subnets from network/vpc and the
# topic from integration/sns.
module "sessions" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/serverless?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "session"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  engine               = "valkey"
  major_engine_version = "8"

  network = {
    vpc_id                     = "vpc-0123456789abcdef0"
    subnet_ids                 = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1", "subnet-0123456789abcdef2"]
    ingress_security_group_ids = { api = "sg-0123456789abcdef0" }
    ingress_cidr_ipv4          = { batch = "10.20.0.0/24" }
  }

  usage_limits = {
    data_storage_gb = { maximum = 50 }
    ecpu_per_second = { minimum = 5000, maximum = 100000 }
  }

  access = {
    users = {
      api     = { access_string = "on ~session:* -@all +@read +@write" }
      reports = {}
    }
  }

  backup = {
    retention_days = 14
    daily_time     = "03:00"
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-prod-alerts"
    thresholds    = { evictions = 1000, read_latency = 5000 }
  }

  tags = {
    Team = "orders"
  }
}

# Memcached has no users, so the security group is the only access control.
module "pages" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/serverless?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "pages"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  engine = "memcached"

  network = {
    vpc_id                     = "vpc-0123456789abcdef0"
    subnet_ids                 = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    ingress_security_group_ids = { api = "sg-0123456789abcdef0" }
  }

  usage_limits = {
    data_storage_gb = { maximum = 10 }
    ecpu_per_second = { maximum = 20000 }
  }
}

output "session_endpoint" {
  value = "${module.sessions.endpoint}:${module.sessions.port}"
}

output "pages_endpoint" {
  value = "${module.pages.endpoint}:${module.pages.port}"
}
