# Terragrunt architecture

The recommended Terragrunt pattern pairs a single canonical Terraform composition stack in `resources/` with sibling environment directories:

```text
infra-live/
├── root.hcl                          # Remote state (S3/DynamoDB) and provider generator
├── resources/                        # Single Terraform stack composing modules
│   ├── kms.tf                        # KMS module pinned to the public Git release
│   ├── vpc.tf                        # VPC module pinned to the public Git release
│   ├── rds.tf                        # RDS module pinned to the public Git release
│   ├── iam.tf                        # Direct IAM roles / policies
│   ├── route53.tf                    # Direct DNS records
│   ├── variables.tf                  # Parameterized inputs
│   └── outputs.tf
├── dev/
│   └── terragrunt.hcl                # immutable Git source for resources, dev inputs
├── qa/
│   └── terragrunt.hcl                # immutable Git source for resources, qa inputs
└── prod/
    └── terragrunt.hcl                # immutable Git source for resources, prod inputs
```

## `root.hcl`

```hcl
remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    bucket         = "company-tf-state-storage-prod"
    key            = "${path_relative_to_include()}/terraform.tfstate"
    region         = "us-east-2"
    encrypt        = true
    kms_key_id     = "arn:aws:kms:us-east-2:123456789012:key/company-global-state-key"
    dynamodb_table = "company-tf-locks"
  }
}

generate "provider" {
  path      = "provider_override.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0, < 7.0.0"
    }
  }
}

provider "aws" {
  region = "us-east-2"
  default_tags {
    tags = {
      Orchestrator = "Terragrunt"
      Repository   = "infra-live"
      Environment  = "${path_relative_to_include()}"
    }
  }
}
EOF
}
```

## `resources/` Composition Example

```hcl
# resources/kms.tf
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "primary"
  deletion_window_in_days = 30
}

# resources/vpc.tf
module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "network"
  cidr_block  = var.vpc_cidr
  subnets     = var.subnets
  nat         = { mode = "regional" }
  kms_key_arn = module.kms.arn
}

# resources/rds.tf
module "db_security_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "db"
  description = "Database of the app"
  vpc_id      = module.vpc.id
}

module "rds" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/instance?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "db"

  engine             = "postgres"
  engine_version     = "17"
  instance_class     = var.db_instance_class
  multi_az           = var.db_multi_az
  subnet_ids         = module.vpc.subnet_ids["database"]
  security_group_ids = [module.db_security_group.id]
  kms_key_arn        = module.kms.arn
  master_user        = { name = "dbadmin", secret_arn = var.db_secret_arn }
  storage            = { size_gb = var.db_size_gb, max_size_gb = var.db_max_size_gb }
}
```

## Environment Terragrunt (`dev/terragrunt.hcl`, `prod/terragrunt.hcl`)

```hcl
# dev/terragrunt.hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::https://github.com/contoso-corporation/infra-live.git//resources?ref=1.0.0"
}

inputs = {
  application = "company"
  environment = "dev"

  vpc_cidr = "10.10.0.0/16"

  subnets = {
    public   = { type = "public", cidr_blocks = { us-east-2a = "10.10.1.0/24", us-east-2b = "10.10.2.0/24" } }
    app      = { type = "private", cidr_blocks = { us-east-2a = "10.10.10.0/24", us-east-2b = "10.10.20.0/24" } }
    database = { type = "isolated", cidr_blocks = { us-east-2a = "10.10.100.0/24", us-east-2b = "10.10.200.0/24" } }
  }

  db_instance_class = "db.t4g.medium"
  db_multi_az       = false
  db_size_gb        = 20
  db_max_size_gb    = 100
  db_secret_arn     = "arn:aws:secretsmanager:us-east-2:111122223333:secret:company-dev-db-AbCdEf"
}
```

```hcl
# prod/terragrunt.hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::https://github.com/contoso-corporation/infra-live.git//resources?ref=1.0.0"
}

inputs = {
  application = "company"
  environment = "prod"

  vpc_cidr = "10.0.0.0/16"

  subnets = {
    public   = { type = "public", cidr_blocks = { us-east-2a = "10.0.1.0/24", us-east-2b = "10.0.2.0/24", us-east-2c = "10.0.3.0/24" } }
    app      = { type = "private", cidr_blocks = { us-east-2a = "10.0.10.0/24", us-east-2b = "10.0.20.0/24", us-east-2c = "10.0.30.0/24" } }
    database = { type = "isolated", cidr_blocks = { us-east-2a = "10.0.100.0/24", us-east-2b = "10.0.200.0/24", us-east-2c = "10.0.210.0/24" } }
  }

  db_instance_class = "db.r7g.xlarge"
  db_multi_az       = true
  db_size_gb        = 100
  db_max_size_gb    = 1000
  db_secret_arn     = "arn:aws:secretsmanager:us-east-2:111122223333:secret:company-prod-db-AbCdEf"
}
```

The rules for sources, versions, state, providers and secrets in such a stack are in
[Consuming modules](consumption.md).

[Documentation index](../README.md#documentation)
