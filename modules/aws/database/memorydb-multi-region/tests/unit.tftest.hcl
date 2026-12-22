# Unit tests with mock providers for each Region alias. Run with: terraform test (from the module root).
# The tests read no real account and create nothing.

mock_provider "aws" {
  alias = "primary"

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }

  mock_resource "aws_memorydb_multi_region_cluster" {
    defaults = {
      arn                       = "arn:aws:memorydb::111122223333:multiregioncluster/valkey-orders-store"
      multi_region_cluster_name = "valkey-orders-dev-store"
      status                    = "available"
    }
  }
}

mock_provider "aws" {
  alias = "replica"

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-west-2"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      aws_account_id = "111122223333"
      enabled        = true
      key_state      = "Enabled"
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
    }
  }
}

variables {
  application         = "orders"
  environment         = "dev"
  name                = "store"
  kms_key_arn         = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  replica_kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
  cluster = {
    node_type = "db.r7g.xlarge"
  }
}

run "defaults" {
  command = plan

  providers = {
    aws.primary = aws.primary
    aws.replica = aws.replica
  }

  assert {
    condition     = aws_memorydb_multi_region_cluster.this.engine == "valkey"
    error_message = "Engine must be valkey."
  }

  assert {
    condition     = aws_memorydb_multi_region_cluster.this.tls_enabled == true
    error_message = "TLS must stay on."
  }

  assert {
    condition     = aws_memorydb_multi_region_cluster.this.multi_region_cluster_name_suffix == "orders-dev-store"
    error_message = "Suffix must default to the rendered name."
  }

  assert {
    condition     = aws_memorydb_multi_region_cluster.this.tags["ManagedBy"] == "Terraform"
    error_message = "ManagedBy tag must be Terraform."
  }
}

run "rejects_small_node_type" {
  command = plan

  providers = {
    aws.primary = aws.primary
    aws.replica = aws.replica
  }

  variables {
    cluster = {
      node_type = "db.r7g.large"
    }
  }

  expect_failures = [var.cluster]
}

run "rejects_engine_below_7_3" {
  command = plan

  providers = {
    aws.primary = aws.primary
    aws.replica = aws.replica
  }

  variables {
    cluster = {
      node_type      = "db.r7g.xlarge"
      engine_version = "7.2"
    }
  }

  expect_failures = [var.cluster]
}

run "rejects_key_alias" {
  command = plan

  providers = {
    aws.primary = aws.primary
    aws.replica = aws.replica
  }

  variables {
    replica_kms_key_arn = "alias/orders-replica"
  }

  expect_failures = [var.replica_kms_key_arn]
}

run "rejects_bad_suffix" {
  command = plan

  providers = {
    aws.primary = aws.primary
    aws.replica = aws.replica
  }

  variables {
    multi_region_cluster_name_suffix = "Orders_Store"
  }

  expect_failures = [var.multi_region_cluster_name_suffix]
}

run "rejects_bad_environment" {
  command = plan

  providers = {
    aws.primary = aws.primary
    aws.replica = aws.replica
  }

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}
