mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_rds_engine_version" {
    defaults = {
      version                   = "16.4"
      version_actual            = "16.4"
      parameter_group_family    = "aurora-postgresql16"
      exportable_log_types      = ["instance", "postgresql", "iam-db-auth-error"]
      supports_global_databases = true
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      availability_zone = "us-east-1a"
      vpc_id            = "vpc-0123456789abcdef0"
    }
  }

  mock_data "aws_security_group" {
    defaults = {
      name   = "orders-dev-ledger-clients"
      vpc_id = "vpc-0123456789abcdef0"
    }
  }

  mock_data "aws_rds_global_cluster" {
    defaults = {
      arn               = "arn:aws:rds::111122223333:global-cluster:orders-global"
      endpoint          = "orders-global.global-abcdefghij.global.rds.amazonaws.com"
      engine            = "aurora-postgresql"
      engine_version    = "16.4"
      storage_encrypted = true
      members           = []
    }
  }

  mock_resource "aws_rds_global_cluster" {
    defaults = {
      id       = "orders-dev-ledger-global"
      arn      = "arn:aws:rds::111122223333:global-cluster:orders-dev-ledger-global"
      endpoint = "orders-dev-ledger-global.global-abcdefghij.global.rds.amazonaws.com"
    }
  }

  mock_resource "aws_rds_cluster" {
    defaults = {
      arn                 = "arn:aws:rds:us-east-1:111122223333:cluster:orders-dev-ledger"
      endpoint            = "orders-dev-ledger.cluster-abcdefghijkl.us-east-1.rds.amazonaws.com"
      reader_endpoint     = "orders-dev-ledger.cluster-ro-abcdefghijkl.us-east-1.rds.amazonaws.com"
      cluster_resource_id = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ"
      port                = 5432
      master_user_secret = [{
        kms_key_id    = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
        secret_arn    = "arn:aws:secretsmanager:us-east-1:111122223333:secret:rds!cluster-0a1b2c3d-AbCdEf"
        secret_status = "active"
      }]
    }
  }

  mock_resource "aws_rds_cluster_instance" {
    defaults = {
      arn = "arn:aws:rds:us-east-1:111122223333:db:orders-dev-ledger-i1"
    }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = {
      arn = "arn:aws:rds:us-east-1:111122223333:subgrp:orders-dev-ledger"
    }
  }

  mock_resource "aws_rds_cluster_parameter_group" {
    defaults = {
      arn = "arn:aws:rds:us-east-1:111122223333:cluster-pg:orders-dev-ledger-aurora-postgresql16"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/orders-dev-ledger-monitoring"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/rds/cluster/orders-dev-ledger/postgresql"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-ledger-mock"
    }
  }
}

# aws.secondary serves every global secondary; each resource sets its own region. The defaults
# describe us-west-2; runs with another secondary Region override the lookups by key.
mock_provider "aws" {
  alias = "secondary"

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_rds_engine_version" {
    defaults = {
      version                   = "16.4"
      version_actual            = "16.4"
      parameter_group_family    = "aurora-postgresql16"
      exportable_log_types      = ["instance", "postgresql", "iam-db-auth-error"]
      supports_global_databases = true
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      availability_zone = "us-west-2a"
      vpc_id            = "vpc-0fedcba9876543210"
    }
  }

  mock_data "aws_security_group" {
    defaults = {
      name   = "orders-dev-ledger-clients"
      vpc_id = "vpc-0fedcba9876543210"
    }
  }

  mock_resource "aws_rds_cluster" {
    defaults = {
      arn                 = "arn:aws:rds:us-west-2:111122223333:cluster:orders-dev-ledger-us-west-2"
      endpoint            = "orders-dev-ledger-us-west-2.cluster-mnopqrstuvwx.us-west-2.rds.amazonaws.com"
      reader_endpoint     = "orders-dev-ledger-us-west-2.cluster-ro-mnopqrstuvwx.us-west-2.rds.amazonaws.com"
      cluster_resource_id = "cluster-SECONDARYUSWEST2ABCDEFGHIJ"
      master_user_secret  = []
    }
  }

  mock_resource "aws_rds_cluster_instance" {
    defaults = {
      arn = "arn:aws:rds:us-west-2:111122223333:db:orders-dev-ledger-us-west-2-i1"
    }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = {
      arn = "arn:aws:rds:us-west-2:111122223333:subgrp:orders-dev-ledger-us-west-2"
    }
  }

  mock_resource "aws_rds_cluster_parameter_group" {
    defaults = {
      arn = "arn:aws:rds:us-west-2:111122223333:cluster-pg:orders-dev-ledger-us-west-2-aurora-postgresql16"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-west-2:111122223333:log-group:/aws/rds/cluster/orders-dev-ledger-us-west-2/postgresql"
    }
  }
}

# Subnet b sits in a second AZ; every run that keeps the default network sees two AZs.
override_data {
  target = data.aws_subnet.this["b"]
  values = {
    availability_zone = "us-east-1b"
    vpc_id            = "vpc-0123456789abcdef0"
  }
}

# The same for the secondary networks the global runs use.
override_data {
  target = data.aws_subnet.secondary["us-west-2/b"]
  values = {
    availability_zone = "us-west-2b"
    vpc_id            = "vpc-0fedcba9876543210"
  }
}

override_data {
  target = data.aws_subnet.secondary["eu-west-1/a"]
  values = {
    availability_zone = "eu-west-1a"
    vpc_id            = "vpc-0eeeeeeeeeeeeeee1"
  }
}

override_data {
  target = data.aws_subnet.secondary["eu-west-1/b"]
  values = {
    availability_zone = "eu-west-1b"
    vpc_id            = "vpc-0eeeeeeeeeeeeeee1"
  }
}

override_data {
  target = data.aws_security_group.secondary["eu-west-1/0"]
  values = {
    name   = "orders-dev-ledger-clients"
    vpc_id = "vpc-0eeeeeeeeeeeeeee1"
  }
}

override_data {
  target = data.aws_kms_key.secondary["eu-west-1"]
  values = {
    arn            = "arn:aws:kms:eu-west-1:111122223333:key/2f6d5e9a-0b3c-4d4e-9f5a-7b8c9d0e1f2a"
    key_state      = "Enabled"
    enabled        = true
    key_manager    = "CUSTOMER"
    key_spec       = "SYMMETRIC_DEFAULT"
    key_usage      = "ENCRYPT_DECRYPT"
    aws_account_id = "111122223333"
  }
}

override_resource {
  target = aws_rds_cluster.secondary["eu-west-1"]
  values = {
    arn                 = "arn:aws:rds:eu-west-1:111122223333:cluster:orders-dev-ledger-eu-west-1"
    endpoint            = "orders-dev-ledger-eu-west-1.cluster-yzabcdefghij.eu-west-1.rds.amazonaws.com"
    reader_endpoint     = "orders-dev-ledger-eu-west-1.cluster-ro-yzabcdefghij.eu-west-1.rds.amazonaws.com"
    cluster_resource_id = "cluster-SECONDARYEUWEST1ABCDEFGHIJ"
    master_user_secret  = []
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "ledger"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  network = {
    subnets = {
      a = "subnet-0aaaaaaaaaaaaaaa1"
      b = "subnet-0bbbbbbbbbbbbbbb2"
    }
    security_group_ids = ["sg-0123456789abcdef1"]
  }
  database = {
    engine_version = "16.4"
  }
}

# ---------------------------------------------------------------------------------------------
# B1 defaults: PostgreSQL Serverless v2, writer plus one reader, encrypted, managed password
# ---------------------------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_rds_cluster.this.cluster_identifier == "orders-dev-ledger" && aws_rds_cluster.this.engine == "aurora-postgresql" && aws_rds_cluster.this.engine_mode == "provisioned" && aws_rds_cluster.this.engine_version == "16.4"
    error_message = "The cluster is aurora-postgresql 16.4 in provisioned mode, named <application>-<environment>-<name>."
  }

  assert {
    condition     = aws_rds_cluster.this.storage_encrypted && aws_rds_cluster.this.storage_type == "aurora"
    error_message = "Storage is encrypted with Aurora Standard storage."
  }

  assert {
    condition     = length(aws_rds_cluster.this.serverlessv2_scaling_configuration) == 1 && aws_rds_cluster.this.serverlessv2_scaling_configuration[0].min_capacity == 0.5 && aws_rds_cluster.this.serverlessv2_scaling_configuration[0].max_capacity == 16
    error_message = "Serverless v2 scales from 0.5 to 16 ACUs."
  }

  assert {
    condition     = keys(aws_rds_cluster_instance.this) == ["i1", "i2"] && alltrue([for instance in aws_rds_cluster_instance.this : instance.instance_class == "db.serverless" && instance.publicly_accessible == false])
    error_message = "One writer and one reader, both db.serverless and private."
  }

  assert {
    condition     = aws_rds_cluster_instance.this["i1"].identifier == "orders-dev-ledger-i1" && aws_rds_cluster_instance.this["i1"].promotion_tier == 0 && aws_rds_cluster_instance.this["i2"].identifier == "orders-dev-ledger-i2" && aws_rds_cluster_instance.this["i2"].promotion_tier == 1
    error_message = "Instances are named <rendered_name>-<key>; the writer has tier 0, readers ha.reader_promotion_tier."
  }

  assert {
    condition     = aws_rds_cluster_instance.this["i1"].availability_zone == "us-east-1a" && aws_rds_cluster_instance.this["i2"].availability_zone == "us-east-1b"
    error_message = "Writer and reader are placed in different AZs."
  }

  assert {
    condition     = aws_rds_cluster.this.manage_master_user_password == true && aws_rds_cluster.this.master_username == "dbadmin" && aws_rds_cluster.this.master_password_wo_version == null && aws_rds_cluster.this.master_password == null
    error_message = "RDS manages the master password for user dbadmin; no plain or write-only password is set."
  }

  assert {
    condition     = aws_rds_cluster.this.deletion_protection == true && aws_rds_cluster.this.skip_final_snapshot == false && aws_rds_cluster.this.final_snapshot_identifier == "orders-dev-ledger-final"
    error_message = "Deletion protection is on and a final snapshot <cluster_identifier>-final is taken."
  }

  assert {
    condition     = aws_rds_cluster.this.backup_retention_period == 7 && aws_rds_cluster.this.copy_tags_to_snapshot == true && aws_rds_cluster.this.delete_automated_backups == false
    error_message = "Native backups keep 7 days, copy tags to snapshots and survive cluster deletion."
  }

  assert {
    condition     = aws_rds_cluster.this.iam_database_authentication_enabled == true && aws_rds_cluster.this.global_cluster_identifier == null
    error_message = "IAM database authentication is on; the cluster is not a global member."
  }

  assert {
    condition     = aws_rds_cluster_parameter_group.this.name == "orders-dev-ledger-aurora-postgresql16" && aws_rds_cluster_parameter_group.this.family == "aurora-postgresql16"
    error_message = "The cluster parameter group is <cluster_identifier>-<family> with the family from the engine lookup."
  }

  assert {
    condition     = length(aws_rds_cluster_parameter_group.this.parameter) == 1 && one([for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.value if parameter.name == "rds.force_ssl"]) == "1"
    error_message = "PostgreSQL enforces TLS with rds.force_ssl = 1."
  }

  assert {
    condition     = aws_rds_cluster.this.db_cluster_parameter_group_name == aws_rds_cluster_parameter_group.this.name && aws_rds_cluster.this.db_subnet_group_name == "orders-dev-ledger"
    error_message = "The cluster uses the module parameter group and subnet group."
  }

  assert {
    condition     = aws_db_subnet_group.this.name == "orders-dev-ledger" && toset(aws_db_subnet_group.this.subnet_ids) == toset(["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"])
    error_message = "The subnet group holds network.subnets."
  }

  assert {
    condition     = toset(aws_rds_cluster.this.vpc_security_group_ids) == toset(["sg-0123456789abcdef1"])
    error_message = "The caller's security groups are attached."
  }

  assert {
    condition     = toset(aws_rds_cluster.this.enabled_cloudwatch_logs_exports) == toset(["postgresql", "iam-db-auth-error"]) && toset(keys(module.log_group)) == toset(["postgresql", "iam-db-auth-error"])
    error_message = "PostgreSQL exports postgresql and iam-db-auth-error by default, one log group each."
  }

  assert {
    condition     = module.log_group["postgresql"].name == "/aws/rds/cluster/orders-dev-ledger/postgresql" && module.log_group["iam-db-auth-error"].kms_key_arn == var.kms_key_arn
    error_message = "Log groups are /aws/rds/cluster/<cluster_identifier>/<type>, encrypted with kms_key_arn."
  }

  assert {
    condition     = aws_rds_cluster.this.monitoring_interval == 60 && aws_rds_cluster.this.monitoring_role_arn == module.monitoring_role[0].arn && alltrue([for instance in aws_rds_cluster_instance.this : instance.monitoring_interval == 60 && instance.monitoring_role_arn == module.monitoring_role[0].arn])
    error_message = "Enhanced Monitoring runs every 60 seconds with the module role, set on the cluster and repeated on instances."
  }

  assert {
    condition     = module.monitoring_role[0].name == "orders-dev-ledger-monitoring"
    error_message = "The Enhanced Monitoring role is <rendered_name>-monitoring."
  }

  assert {
    condition     = aws_rds_cluster.this.performance_insights_enabled == true && aws_rds_cluster.this.performance_insights_retention_period == 7 && aws_rds_cluster.this.database_insights_mode == "standard"
    error_message = "Performance Insights keeps 7 days and Database Insights is explicitly standard."
  }

  assert {
    condition     = aws_rds_cluster.this.tags["Name"] == "orders-dev-ledger" && aws_rds_cluster.this.tags["ManagedBy"] == "Terraform" && aws_rds_cluster.this.tags["Application"] == "orders" && aws_rds_cluster.this.tags["Environment"] == "dev"
    error_message = "The cluster carries the four governance tags."
  }

  assert {
    condition     = aws_rds_cluster_instance.this["i2"].tags["Name"] == "orders-dev-ledger-i2" && aws_db_subnet_group.this.tags["Name"] == "orders-dev-ledger"
    error_message = "Instances override only Name."
  }

  assert {
    condition     = output.id == "orders-dev-ledger" && output.name == "orders-dev-ledger" && output.arn == "arn:aws:rds:us-east-1:111122223333:cluster:orders-dev-ledger"
    error_message = "id, name and arn are set."
  }

  assert {
    condition     = output.endpoint == "orders-dev-ledger.cluster-abcdefghijkl.us-east-1.rds.amazonaws.com" && output.reader_endpoint == "orders-dev-ledger.cluster-ro-abcdefghijkl.us-east-1.rds.amazonaws.com" && output.port == 5432
    error_message = "endpoint, reader_endpoint and port come from the cluster."
  }

  assert {
    condition     = output.master_user_secret_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:rds!cluster-0a1b2c3d-AbCdEf" && output.cluster_resource_id == "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    error_message = "The managed secret ARN and cluster resource ID are exported."
  }

  assert {
    condition     = output.instance_ids == { i1 = "orders-dev-ledger-i1", i2 = "orders-dev-ledger-i2" } && output.db_subnet_group_name == "orders-dev-ledger" && output.parameter_group_name == "orders-dev-ledger-aurora-postgresql16"
    error_message = "instance_ids, db_subnet_group_name and parameter_group_name are exported."
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::111122223333:role/orders-dev-ledger-monitoring" && toset(keys(output.log_group_arns)) == toset(["postgresql", "iam-db-auth-error"])
    error_message = "role_arn and log_group_arns are exported."
  }

  assert {
    condition     = output.alarm_arns == {} && length(module.alarms) == 0
    error_message = "Alarms are off by default."
  }

  assert {
    condition     = output.reader_autoscaling_target == null
    error_message = "Serverless v2 has no reader Auto Scaling target."
  }

  assert {
    condition     = length(aws_rds_cluster_role_association.this) == 0
    error_message = "No roles are associated by default."
  }
}

# ---------------------------------------------------------------------------------------------
# B2 to B5: tags, environment label, long names
# ---------------------------------------------------------------------------------------------

run "caller_tags" {
  command = plan

  variables {
    tags = { CostCentre = "cc-42", Team = "ledger" }
  }

  assert {
    condition     = aws_rds_cluster.this.tags["CostCentre"] == "cc-42" && aws_db_subnet_group.this.tags["Team"] == "ledger" && aws_rds_cluster_parameter_group.this.tags["Team"] == "ledger" && aws_rds_cluster_instance.this["i1"].tags["Team"] == "ledger"
    error_message = "Caller tags reach every taggable resource."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = { Name = "override", ManagedBy = "someone", Application = "other", Environment = "qa" }
  }

  assert {
    condition     = aws_rds_cluster.this.tags["Name"] == "orders-dev-ledger" && aws_rds_cluster.this.tags["ManagedBy"] == "Terraform" && aws_rds_cluster.this.tags["Application"] == "orders" && aws_rds_cluster.this.tags["Environment"] == "dev"
    error_message = "Governance tags win over caller tags."
  }
}

run "environment_label" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = aws_rds_cluster.this.cluster_identifier == "orders-prod-ledger" && aws_rds_cluster.this.tags["Environment"] == "prod"
    error_message = "environment changes the name and the tag."
  }

  assert {
    condition     = aws_rds_cluster.this.deletion_protection && aws_rds_cluster.this.backup_retention_period == 7 && length(aws_rds_cluster_instance.this) == 2 && length(module.alarms) == 0
    error_message = "environment is a label: no default changes with it."
  }
}

run "long_name" {
  command = plan

  variables {
    name = "settlement-reconciliation-ledger-for-the-payments-team"
  }

  assert {
    condition     = aws_rds_cluster.this.cluster_identifier == "orders-dev-settlement-reconciliation-ledger-for-the-payme-${substr(md5("orders-dev-settlement-reconciliation-ledger-for-the-payments-team"), 0, 5)}" && length(aws_rds_cluster.this.cluster_identifier) == 63
    error_message = "A rendered name above 63 characters is truncated to 57 characters plus - and a 5-character hash."
  }

  assert {
    condition     = alltrue([for instance in aws_rds_cluster_instance.this : length(instance.identifier) == 63 && endswith(instance.identifier, "-${substr(md5("orders-dev-settlement-reconciliation-ledger-for-the-payments-team"), 0, 5)}-${split("-", instance.identifier)[length(split("-", instance.identifier)) - 1]}")])
    error_message = "Instance identifiers keep 63 characters: prefix, hash and key."
  }

  assert {
    condition     = aws_rds_cluster.this.final_snapshot_identifier == "${aws_rds_cluster.this.cluster_identifier}-final" && aws_db_subnet_group.this.name == aws_rds_cluster.this.cluster_identifier && startswith(aws_rds_cluster_parameter_group.this.name, "${aws_rds_cluster.this.cluster_identifier}-")
    error_message = "Snapshot, subnet group and parameter group names follow the truncated identifier."
  }

  assert {
    condition     = aws_rds_cluster.this.tags["Name"] == "orders-dev-settlement-reconciliation-ledger-for-the-payments-team"
    error_message = "The Name tag keeps the full rendered name."
  }
}

run "long_name_no_double_hyphen" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-bbbbbbbbbb"
  }

  assert {
    condition     = !strcontains(aws_rds_cluster.this.cluster_identifier, "--") && length(aws_rds_cluster.this.cluster_identifier) == 62 && alltrue([for instance in aws_rds_cluster_instance.this : !strcontains(instance.identifier, "--") && length(instance.identifier) <= 63])
    error_message = "Truncation drops a trailing hyphen so identifiers never hold a double hyphen."
  }
}

# ---------------------------------------------------------------------------------------------
# B6 KMS: the key reaches every encrypted surface; six key checks
# ---------------------------------------------------------------------------------------------

run "kms_key" {
  command = plan

  assert {
    condition     = aws_rds_cluster.this.kms_key_id == var.kms_key_arn && aws_rds_cluster.this.master_user_secret_kms_key_id == var.kms_key_arn && aws_rds_cluster.this.performance_insights_kms_key_id == var.kms_key_arn
    error_message = "Storage, the managed secret and Performance Insights use kms_key_arn."
  }

  assert {
    condition     = output.kms_key_arn == var.kms_key_arn
    error_message = "kms_key_arn is read back from the cluster."
  }
}

run "kms_disabled_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_aws_managed_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_rsa_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_wrong_usage_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_account_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:000000000000:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "000000000000"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_region_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_other_partition_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws-us-gov:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws-us-gov:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_multi_region_key_accepted" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
  }

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  assert {
    condition     = aws_rds_cluster.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
    error_message = "A multi-Region key ARN in the cluster's Region is accepted."
  }
}

# V4
run "kms_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_id_not_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }

  expect_failures = [var.kms_key_arn]
}

# A missing key. kms_key_arn is required and nullable = false, so null is a hard input error that
# expect_failures cannot catch and a null run would abort this file. The empty string is the
# checkable form of a missing key.
run "key_empty" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

# ---------------------------------------------------------------------------------------------
# Master password modes
# ---------------------------------------------------------------------------------------------

run "write_only_password" {
  command = apply

  variables {
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
  }

  assert {
    condition     = aws_rds_cluster.this.manage_master_user_password == null && aws_rds_cluster.this.master_password_wo_version == 1
    error_message = "Write-only mode sets master_password_wo_version and does not ask RDS to manage the password."
  }

  assert {
    condition     = nonsensitive(aws_rds_cluster.this.master_password == null)
    error_message = "No plain master_password is ever set."
  }

  assert {
    condition     = output.master_user_secret_arn == null && output.consumer_policy_json == null
    error_message = "Write-only mode exports no secret ARN and, with no IAM database users, no consumer policy."
  }
}

run "managed_password_consumer_policy" {
  command = apply

  variables {
    access = { iam_db_users = ["app_writer", "app_reader"] }
  }

  assert {
    condition     = [for statement in jsondecode(output.consumer_policy_json).Statement : statement.Sid] == ["ReadMasterUserSecret", "DecryptMasterUserSecret", "ConnectAsIamDatabaseUsers"]
    error_message = "The consumer policy reads the secret, decrypts it through Secrets Manager and connects as the IAM users."
  }

  assert {
    condition     = jsondecode(output.consumer_policy_json).Statement[0].Resource == output.master_user_secret_arn && toset(jsondecode(output.consumer_policy_json).Statement[0].Action) == toset(["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"])
    error_message = "Secret statement: DescribeSecret and GetSecretValue on the managed secret only."
  }

  assert {
    condition     = jsondecode(output.consumer_policy_json).Statement[1].Action == "kms:Decrypt" && jsondecode(output.consumer_policy_json).Statement[1].Resource == var.kms_key_arn && jsondecode(output.consumer_policy_json).Statement[1].Condition.StringEquals["kms:ViaService"] == "secretsmanager.us-east-1.amazonaws.com"
    error_message = "Key statement: kms:Decrypt on kms_key_arn through secretsmanager.<region>.amazonaws.com."
  }

  assert {
    condition     = jsondecode(output.consumer_policy_json).Statement[2].Action == "rds-db:connect" && jsondecode(output.consumer_policy_json).Statement[2].Resource == ["arn:aws:rds-db:us-east-1:111122223333:dbuser:cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ/app_reader", "arn:aws:rds-db:us-east-1:111122223333:dbuser:cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ/app_writer"]
    error_message = "rds-db:connect names dbuser:<cluster_resource_id>/<user> per IAM user."
  }

  # B7: no wildcard anywhere in the module-written policy.
  assert {
    condition     = !strcontains(output.consumer_policy_json, "*")
    error_message = "The consumer policy has no * in actions or resources."
  }
}

# V9
run "managed_password_with_version_fails" {
  command = plan

  variables {
    master_user = { manage_password = true, password_wo_version = 1 }
  }

  expect_failures = [var.master_user]
}

run "write_only_without_version_fails" {
  command = plan

  variables {
    master_user        = { manage_password = false }
    master_password_wo = "Str0ngPassw0rd"
  }

  expect_failures = [var.master_user]
}

run "write_only_version_fraction_fails" {
  command = plan

  variables {
    master_user        = { manage_password = false, password_wo_version = 1.5 }
    master_password_wo = "Str0ngPassw0rd"
  }

  expect_failures = [var.master_user]
}

run "write_only_with_null_password_fails" {
  command = plan

  variables {
    master_user = { manage_password = false, password_wo_version = 1 }
  }

  expect_failures = [aws_rds_cluster.this]
}

run "managed_password_with_write_only_password_fails" {
  command = plan

  variables {
    master_password_wo = "Str0ngPassw0rd"
  }

  expect_failures = [aws_rds_cluster.this]
}

# V10
# manage_password = null cannot fail: optional(bool, true) replaces an explicit null with the
# default before validation runs. The former "!= null" validation was unreachable and was removed;
# this run pins the default instead.
run "manage_password_null_takes_default" {
  command = plan

  variables {
    master_user = { manage_password = null }
  }

  assert {
    condition     = aws_rds_cluster.this.manage_master_user_password == true && aws_rds_cluster.this.master_password_wo_version == null
    error_message = "manage_password = null becomes true: RDS manages the password."
  }
}

run "username_invalid_fails" {
  command = plan

  variables {
    master_user = { username = "1admin" }
  }

  expect_failures = [var.master_user]
}

run "username_too_long_fails" {
  command = plan

  variables {
    master_user = { username = "administrator1234" }
  }

  expect_failures = [var.master_user]
}

run "password_too_short_fails" {
  command = plan

  variables {
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Short1"
  }

  expect_failures = [var.master_password_wo]
}

run "password_forbidden_character_fails" {
  command = plan

  variables {
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ng@Passw0rd"
  }

  expect_failures = [var.master_password_wo]
}

run "password_too_long_fails" {
  command = plan

  variables {
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rdStr0ngPassw0rdStr0ngPassw0rd"
  }

  expect_failures = [var.master_password_wo]
}

# ---------------------------------------------------------------------------------------------
# Provisioned aurora-mysql 8.x
# ---------------------------------------------------------------------------------------------

run "mysql_provisioned" {
  state_key = "aurora_mysql"
  command   = apply

  variables {
    database = { engine = "aurora-mysql", engine_version = "8.0.mysql_aurora.3.08.0" }
    capacity = { instance_class = "db.r6g.large" }
    access   = { tls_min_version = "TLSv1.3" }
    alarms   = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts" }
  }

  override_data {
    target = data.aws_rds_engine_version.this
    values = {
      version                   = "8.0.mysql_aurora.3.08.0"
      version_actual            = "8.0.mysql_aurora.3.08.0"
      parameter_group_family    = "aurora-mysql8.0"
      exportable_log_types      = ["audit", "error", "general", "instance", "slowquery", "iam-db-auth-error"]
      supports_global_databases = true
    }
  }

  assert {
    condition     = aws_rds_cluster.this.engine == "aurora-mysql" && length(aws_rds_cluster.this.serverlessv2_scaling_configuration) == 0 && alltrue([for instance in aws_rds_cluster_instance.this : instance.instance_class == "db.r6g.large"])
    error_message = "A provisioned class gets no Serverless v2 block and every instance uses it."
  }

  assert {
    condition     = aws_rds_cluster_parameter_group.this.name == "orders-dev-ledger-aurora-mysql8-0" && aws_rds_cluster_parameter_group.this.family == "aurora-mysql8.0"
    error_message = "The family dot becomes a hyphen in the parameter group name."
  }

  assert {
    condition     = one([for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.value if parameter.name == "require_secure_transport"]) == "ON" && one([for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.value if parameter.name == "tls_version"]) == "TLSv1.3"
    error_message = "MySQL enforces TLS with require_secure_transport = ON and tls_version from access.tls_min_version."
  }

  assert {
    condition     = toset(aws_rds_cluster.this.enabled_cloudwatch_logs_exports) == toset(["error", "iam-db-auth-error"])
    error_message = "MySQL exports error and iam-db-auth-error by default."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["cpu_utilization", "freeable_memory", "replica_lag", "volume_bytes_left"])
    error_message = "MySQL provisioned alarms include volume_bytes_left and not acu_utilization."
  }

  assert {
    condition     = output.reader_autoscaling_target == { service_namespace = "rds", scalable_dimension = "rds:cluster:ReadReplicaCount", resource_id = "cluster:orders-dev-ledger" }
    error_message = "A provisioned cluster exports the reader Auto Scaling target."
  }
}

run "mysql_tls12_default" {
  state_key = "aurora_mysql"
  command   = plan

  variables {
    database = { engine = "aurora-mysql", engine_version = "8.0" }
    capacity = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_rds_engine_version.this
    values = {
      version_actual         = "8.0.mysql_aurora.3.08.0"
      parameter_group_family = "aurora-mysql8.0"
      exportable_log_types   = ["audit", "error", "general", "instance", "slowquery", "iam-db-auth-error"]
    }
  }

  assert {
    condition     = one([for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.value if parameter.name == "tls_version"]) == "TLSv1.2,TLSv1.3"
    error_message = "TLSv1.2 minimum allows TLS 1.2 and 1.3."
  }
}

# ---------------------------------------------------------------------------------------------
# HA and placement
# ---------------------------------------------------------------------------------------------

run "ha_single_writer" {
  command = plan

  variables {
    ha     = { multi_az = false, reader_count = 0 }
    alarms = { create = true }
  }

  assert {
    condition     = keys(aws_rds_cluster_instance.this) == ["i1"] && aws_rds_cluster_instance.this["i1"].promotion_tier == 0 && aws_rds_cluster_instance.this["i1"].availability_zone == "us-east-1a"
    error_message = "multi_az = false creates the writer only."
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["cpu_utilization", "freeable_memory", "acu_utilization"])
    error_message = "With no readers replica_lag is not created."
  }
}

run "ha_round_robin_over_sorted_azs" {
  command = plan

  # Own state: shows placement for a new cluster, not the AZs earlier runs stored.
  state_key = "round_robin"

  variables {
    network = {
      subnets = {
        a = "subnet-0aaaaaaaaaaaaaaa1"
        b = "subnet-0bbbbbbbbbbbbbbb2"
        c = "subnet-0ccccccccccccccc3"
      }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
    ha = { reader_count = 3, reader_promotion_tier = 2 }
  }

  override_data {
    target = data.aws_subnet.this["a"]
    values = { availability_zone = "us-east-1c", vpc_id = "vpc-0123456789abcdef0" }
  }

  override_data {
    target = data.aws_subnet.this["b"]
    values = { availability_zone = "us-east-1a", vpc_id = "vpc-0123456789abcdef0" }
  }

  override_data {
    target = data.aws_subnet.this["c"]
    values = { availability_zone = "us-east-1b", vpc_id = "vpc-0123456789abcdef0" }
  }

  assert {
    condition     = [for key in ["i1", "i2", "i3", "i4"] : aws_rds_cluster_instance.this[key].availability_zone] == ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1a"]
    error_message = "Instances go round-robin over the AZs sorted by name, not by subnet label."
  }

  assert {
    condition     = [for key in ["i1", "i2", "i3", "i4"] : aws_rds_cluster_instance.this[key].promotion_tier] == [0, 2, 2, 2]
    error_message = "Readers take ha.reader_promotion_tier."
  }
}

# R1 placement stability: adding a subnet in an AZ that sorts first shifts the round-robin index.
# availability_zone is ForceNew, so without ignore_changes the writer and reader would both be
# replaced. Both runs share their own state.
run "ha_placement_before_subnet_add" {
  command   = apply
  state_key = "placement"

  variables {
    network = {
      subnets = {
        b = "subnet-0bbbbbbbbbbbbbbb2"
        c = "subnet-0ccccccccccccccc3"
      }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
  }

  override_data {
    target = data.aws_subnet.this["c"]
    values = { availability_zone = "us-east-1c", vpc_id = "vpc-0123456789abcdef0" }
  }

  assert {
    condition     = aws_rds_cluster_instance.this["i1"].availability_zone == "us-east-1b" && aws_rds_cluster_instance.this["i2"].availability_zone == "us-east-1c"
    error_message = "Before the change the writer is in us-east-1b and the reader in us-east-1c."
  }
}

run "ha_subnet_add_keeps_placement" {
  command   = apply
  state_key = "placement"

  variables {
    network = {
      subnets = {
        a = "subnet-0aaaaaaaaaaaaaaa1"
        b = "subnet-0bbbbbbbbbbbbbbb2"
        c = "subnet-0ccccccccccccccc3"
      }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
    ha = { reader_count = 2 }
  }

  override_data {
    target = data.aws_subnet.this["c"]
    values = { availability_zone = "us-east-1c", vpc_id = "vpc-0123456789abcdef0" }
  }

  # Without ignore_changes the planned AZs would be us-east-1a for i1 and us-east-1b for i2.
  assert {
    condition     = aws_rds_cluster_instance.this["i1"].availability_zone == "us-east-1b" && aws_rds_cluster_instance.this["i2"].availability_zone == "us-east-1c"
    error_message = "A subnet in an earlier-sorting AZ does not move (replace) the writer or the existing reader."
  }

  assert {
    condition     = aws_rds_cluster_instance.this["i3"].availability_zone == "us-east-1c" && toset(aws_db_subnet_group.this.subnet_ids) == toset(["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2", "subnet-0ccccccccccccccc3"])
    error_message = "A new reader takes the round-robin AZ for its index over the new AZ list; the subnet group gains the subnet in place."
  }
}

# V17
run "ha_too_many_readers_fails" {
  command = plan

  variables {
    ha = { reader_count = 15 }
  }

  expect_failures = [var.ha]
}

run "ha_fractional_readers_fails" {
  command = plan

  variables {
    ha = { reader_count = 1.5 }
  }

  expect_failures = [var.ha]
}

run "ha_promotion_tier_fails" {
  command = plan

  variables {
    ha = { reader_promotion_tier = 16 }
  }

  expect_failures = [var.ha]
}

run "ha_multi_az_without_reader_fails" {
  command = plan

  variables {
    ha = { multi_az = true, reader_count = 0 }
  }

  expect_failures = [var.ha]
}

run "ha_single_az_with_reader_fails" {
  command = plan

  variables {
    ha = { multi_az = false, reader_count = 1 }
  }

  expect_failures = [var.ha]
}

# ---------------------------------------------------------------------------------------------
# Logs
# ---------------------------------------------------------------------------------------------

run "logs_none" {
  command = plan

  variables {
    logging = { exports = [] }
  }

  assert {
    condition     = length(aws_rds_cluster.this.enabled_cloudwatch_logs_exports) == 0 && length(module.log_group) == 0 && output.log_group_arns == {}
    error_message = "exports = [] exports nothing and creates no log group."
  }
}

run "logs_custom" {
  command = apply

  variables {
    logging = { exports = ["instance", "postgresql"], retention_in_days = 365 }
  }

  assert {
    condition     = toset(aws_rds_cluster.this.enabled_cloudwatch_logs_exports) == toset(["instance", "postgresql"]) && toset(keys(output.log_group_arns)) == toset(["instance", "postgresql"])
    error_message = "One log group per exported type."
  }

  assert {
    condition     = module.log_group["instance"].name == "/aws/rds/cluster/orders-dev-ledger/instance" && module.log_group["instance"].kms_key_arn == var.kms_key_arn
    error_message = "Each log group is named for the type and encrypted with kms_key_arn."
  }
}

# V8
run "logs_type_not_for_engine_fails" {
  command = plan

  variables {
    logging = { exports = ["slowquery"] }
  }

  expect_failures = [var.logging]
}

# V22
run "logs_retention_invalid_fails" {
  command = plan

  variables {
    logging = { retention_in_days = 2 }
  }

  expect_failures = [var.logging]
}

# L4
run "logs_type_not_exportable_fails" {
  command = plan

  variables {
    logging = { exports = ["instance"] }
  }

  override_data {
    target = data.aws_rds_engine_version.this
    values = {
      version_actual         = "16.4"
      parameter_group_family = "aurora-postgresql16"
      exportable_log_types   = ["postgresql"]
    }
  }

  expect_failures = [data.aws_rds_engine_version.this]
}

run "engine_version_no_match_fails" {
  command = plan

  override_data {
    target = data.aws_rds_engine_version.this
    values = {
      version_actual         = ""
      parameter_group_family = ""
      exportable_log_types   = ["instance", "postgresql", "iam-db-auth-error"]
    }
  }

  expect_failures = [data.aws_rds_engine_version.this]
}

# ---------------------------------------------------------------------------------------------
# Enhanced Monitoring, Performance Insights and boundary (B9)
# ---------------------------------------------------------------------------------------------

run "enhanced_monitoring_off" {
  command = plan

  variables {
    monitoring = { enhanced = { enabled = false } }
  }

  assert {
    condition     = length(module.monitoring_role) == 0 && output.role_arn == null && aws_rds_cluster.this.monitoring_interval == 0 && alltrue([for instance in aws_rds_cluster_instance.this : instance.monitoring_interval == 0])
    error_message = "Enhanced Monitoring off creates no role and sets the interval to 0."
  }
}

run "enhanced_monitoring_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
    monitoring               = { enhanced = { interval_seconds = 15 } }
  }

  assert {
    condition     = length(module.monitoring_role) == 1 && aws_rds_cluster.this.monitoring_interval == 15
    error_message = "Enhanced Monitoring uses the module role at the given interval; the boundary is passed to the role module."
  }
}

run "insights_off" {
  command = plan

  variables {
    monitoring = { insights = { enabled = false } }
  }

  assert {
    condition     = aws_rds_cluster.this.performance_insights_enabled == false && aws_rds_cluster.this.database_insights_mode == "standard"
    error_message = "Performance Insights can be turned off; Database Insights stays standard."
  }
}

run "insights_advanced" {
  command = plan

  variables {
    monitoring = { insights = { mode = "advanced", retention_days = 465 } }
  }

  assert {
    condition     = aws_rds_cluster.this.database_insights_mode == "advanced" && aws_rds_cluster.this.performance_insights_retention_period == 465
    error_message = "Advanced mode with 465 days of Performance Insights."
  }
}

# V20
run "monitoring_interval_invalid_fails" {
  command = plan

  variables {
    monitoring = { enhanced = { interval_seconds = 2 } }
  }

  expect_failures = [var.monitoring]
}

run "monitoring_enabled_zero_interval_fails" {
  command = plan

  variables {
    monitoring = { enhanced = { enabled = true, interval_seconds = 0 } }
  }

  expect_failures = [var.monitoring]
}

# V21
run "insights_retention_invalid_fails" {
  command = plan

  variables {
    monitoring = { insights = { retention_days = 30 } }
  }

  expect_failures = [var.monitoring]
}

run "insights_advanced_without_465_fails" {
  command = plan

  variables {
    monitoring = { insights = { mode = "advanced" } }
  }

  expect_failures = [var.monitoring]
}

run "insights_mode_invalid_fails" {
  command = plan

  variables {
    monitoring = { insights = { mode = "basic" } }
  }

  expect_failures = [var.monitoring]
}

# V29
run "permissions_boundary_invalid_fails" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/not-a-policy"
  }

  expect_failures = [var.permissions_boundary_arn]
}

# ---------------------------------------------------------------------------------------------
# B8 alarms
# ---------------------------------------------------------------------------------------------

run "alarms_serverless_postgresql" {
  command = apply

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"
      disabled      = ["freeable_memory"]
      thresholds    = { cpu_utilization = 70, acu_utilization = 95 }
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["cpu_utilization", "replica_lag", "acu_utilization"])
    error_message = "Serverless PostgreSQL with one reader alarms on CPU, replica lag and ACU; disabled skips freeable_memory."
  }

  assert {
    condition     = local.alarms["cpu_utilization"].threshold == 70 && local.alarms["acu_utilization"].threshold == 95 && local.alarms["replica_lag"].threshold == 1000
    error_message = "thresholds override single defaults."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/RDS" && alarm.evaluation_periods == 3 && alarm.period == 300 && alarm.treat_missing_data == "notBreaching" && alarm.dimensions["DBClusterIdentifier"] == "orders-dev-ledger"])
    error_message = "Alarms use AWS/RDS, three 5-minute periods, notBreaching and the cluster dimension."
  }

  assert {
    condition     = local.alarms["cpu_utilization"].dimensions["Role"] == "WRITER" && !contains(keys(local.alarms["replica_lag"].dimensions), "Role")
    error_message = "Writer metrics carry Role = WRITER; replica lag is cluster-wide."
  }
}

# V27
run "alarms_unknown_key_fails" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu = 70 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_disabled_key_fails" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["connections"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_sns_invalid_fails" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:alerts" }
  }

  expect_failures = [var.alarms]
}

run "alarms_negative_threshold_fails" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { cpu_utilization = -1 } }
  }

  expect_failures = [var.alarms]
}

# V28
run "alarms_acu_on_provisioned_fails" {
  command = plan

  variables {
    capacity = { instance_class = "db.r6g.large" }
    alarms   = { create = true, thresholds = { acu_utilization = 80 } }
  }

  expect_failures = [var.alarms]
}

run "alarms_volume_on_postgresql_fails" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["volume_bytes_left"] }
  }

  expect_failures = [var.alarms]
}

run "alarms_replica_lag_without_readers_fails" {
  command = plan

  variables {
    ha     = { multi_az = false, reader_count = 0 }
    alarms = { create = true, thresholds = { replica_lag = 500 } }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------------------------
# Global database: off by default, create, existing, secondaries
# ---------------------------------------------------------------------------------------------

run "global_off_by_default" {
  command = apply

  assert {
    condition     = length(aws_rds_global_cluster.this) == 0 && length(data.aws_rds_global_cluster.this) == 0 && length(aws_rds_cluster.secondary) == 0 && length(aws_rds_cluster_instance.secondary) == 0 && length(data.aws_caller_identity.secondary) == 0 && length(data.aws_kms_key.secondary) == 0
    error_message = "With global.cluster = none nothing global is read or created and aws.secondary is never used."
  }

  assert {
    condition     = output.global_cluster_id == null && output.global_cluster_arn == null && output.global_endpoint == null
    error_message = "Global outputs are null without a global database."
  }

  assert {
    condition = output.regional_endpoints == {
      "us-east-1" = {
        cluster_id      = "orders-dev-ledger"
        cluster_arn     = "arn:aws:rds:us-east-1:111122223333:cluster:orders-dev-ledger"
        endpoint        = "orders-dev-ledger.cluster-abcdefghijkl.us-east-1.rds.amazonaws.com"
        reader_endpoint = "orders-dev-ledger.cluster-ro-abcdefghijkl.us-east-1.rds.amazonaws.com"
      }
    }
    error_message = "regional_endpoints holds only the primary Region."
  }
}

run "global_create_primary_only" {
  command = apply

  variables {
    global             = { cluster = "create" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  assert {
    condition     = aws_rds_global_cluster.this[0].global_cluster_identifier == "orders-dev-ledger-global" && aws_rds_global_cluster.this[0].source_db_cluster_identifier == aws_rds_cluster.this.arn
    error_message = "The global cluster <rendered_name>-global is created from the primary cluster."
  }

  assert {
    condition     = aws_rds_global_cluster.this[0].force_destroy == true && aws_rds_global_cluster.this[0].deletion_protection == true && aws_rds_global_cluster.this[0].tags["Name"] == "orders-dev-ledger-global"
    error_message = "force_destroy (required with a source cluster), deletion protection from protection, Name tag overridden."
  }

  assert {
    condition     = aws_rds_cluster.this.global_cluster_identifier == null && length(data.aws_rds_global_cluster.this) == 0
    error_message = "With create the primary does not name the global cluster (the source does) and nothing is looked up."
  }

  assert {
    condition     = output.global_cluster_id == "orders-dev-ledger-global" && output.global_cluster_arn == "arn:aws:rds::111122223333:global-cluster:orders-dev-ledger-global" && output.global_endpoint == "orders-dev-ledger-global.global-abcdefghij.global.rds.amazonaws.com"
    error_message = "Global id, ARN and writer endpoint are exported."
  }
}

run "global_create_with_secondaries" {
  command = apply

  variables {
    global = {
      cluster = "create"
      secondaries = [
        {
          region         = "us-west-2"
          kms_key_arn    = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
          network        = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
          instance_count = 2
        },
        {
          region              = "eu-west-1"
          kms_key_arn         = "arn:aws:kms:eu-west-1:111122223333:key/2f6d5e9a-0b3c-4d4e-9f5a-7b8c9d0e1f2a"
          network             = { subnets = { a = "subnet-0aaaaaaaaaaaaaac1", b = "subnet-0bbbbbbbbbbbbbbd2" }, security_group_ids = ["sg-0123456789abcdef3"] }
          instance_count      = 0
          deletion_protection = true
        },
      ]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
    access             = { iam_db_users = ["ledger_app"] }
  }

  assert {
    condition     = keys(aws_rds_cluster.secondary) == ["eu-west-1", "us-west-2"] && aws_rds_cluster.secondary["us-west-2"].cluster_identifier == "orders-dev-ledger-us-west-2" && aws_rds_cluster.secondary["eu-west-1"].cluster_identifier == "orders-dev-ledger-eu-west-1"
    error_message = "One secondary cluster per Region, named <rendered_name>-<region> (names are unique across Regions)."
  }

  assert {
    condition     = alltrue([for region, cluster in aws_rds_cluster.secondary : cluster.region == region && cluster.global_cluster_identifier == aws_rds_global_cluster.this[0].id && cluster.source_region == "us-east-1"])
    error_message = "Each secondary sits in its Region, joins the created global cluster and names the primary's Region as source_region."
  }

  assert {
    condition     = alltrue([for cluster in aws_rds_cluster.secondary : cluster.engine == "aurora-postgresql" && cluster.engine_version == "16.4" && cluster.engine_mode == "provisioned"])
    error_message = "Secondaries run the primary's engine and resolved engine version."
  }

  assert {
    condition     = aws_rds_cluster.secondary["us-west-2"].kms_key_id == "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" && aws_rds_cluster.secondary["eu-west-1"].kms_key_id == "arn:aws:kms:eu-west-1:111122223333:key/2f6d5e9a-0b3c-4d4e-9f5a-7b8c9d0e1f2a" && alltrue([for cluster in aws_rds_cluster.secondary : cluster.storage_encrypted && cluster.performance_insights_kms_key_id == cluster.kms_key_id])
    error_message = "Each secondary is encrypted with its own Region's key, Performance Insights included."
  }

  assert {
    condition     = aws_rds_cluster.secondary["us-west-2"].deletion_protection == true && aws_rds_cluster.secondary["eu-west-1"].deletion_protection == true && aws_rds_cluster.secondary["us-west-2"].final_snapshot_identifier == "orders-dev-ledger-us-west-2-final"
    error_message = "Secondaries follow protection.deletion_protection and take their own final snapshot."
  }

  assert {
    condition     = aws_rds_cluster.secondary["us-west-2"].db_cluster_parameter_group_name == "orders-dev-ledger-us-west-2-aurora-postgresql16" && one([for parameter in aws_rds_cluster_parameter_group.secondary["us-west-2"].parameter : parameter.value if parameter.name == "rds.force_ssl"]) == "1" && aws_rds_cluster_parameter_group.secondary["us-west-2"].region == "us-west-2"
    error_message = "Each secondary has its own parameter group in its Region with TLS enforced."
  }

  assert {
    condition     = aws_db_subnet_group.secondary["us-west-2"].name == "orders-dev-ledger-us-west-2" && toset(aws_db_subnet_group.secondary["us-west-2"].subnet_ids) == toset(["subnet-0aaaaaaaaaaaaaab1", "subnet-0bbbbbbbbbbbbbbc2"]) && toset(aws_rds_cluster.secondary["us-west-2"].vpc_security_group_ids) == toset(["sg-0123456789abcdef2"])
    error_message = "Each secondary uses its own subnet group and security groups."
  }

  assert {
    condition     = toset(keys(aws_cloudwatch_log_group.secondary)) == toset(["us-west-2/postgresql", "us-west-2/iam-db-auth-error", "eu-west-1/postgresql", "eu-west-1/iam-db-auth-error"]) && aws_cloudwatch_log_group.secondary["us-west-2/postgresql"].name == "/aws/rds/cluster/orders-dev-ledger-us-west-2/postgresql" && aws_cloudwatch_log_group.secondary["eu-west-1/postgresql"].kms_key_id == aws_rds_cluster.secondary["eu-west-1"].kms_key_id && aws_cloudwatch_log_group.secondary["us-west-2/postgresql"].retention_in_days == 90
    error_message = "Each secondary exports to its own encrypted log groups, created by the module."
  }

  assert {
    condition     = toset(aws_rds_cluster.secondary["us-west-2"].enabled_cloudwatch_logs_exports) == toset(["postgresql", "iam-db-auth-error"])
    error_message = "Secondaries export the same log types as the primary."
  }

  assert {
    condition     = keys(aws_rds_cluster_instance.secondary) == ["us-west-2/i1", "us-west-2/i2"] && aws_rds_cluster_instance.secondary["us-west-2/i1"].identifier == "orders-dev-ledger-us-west-2-i1" && aws_rds_cluster_instance.secondary["us-west-2/i1"].promotion_tier == 0 && aws_rds_cluster_instance.secondary["us-west-2/i2"].promotion_tier == 1
    error_message = "us-west-2 has two instances; eu-west-1 is headless."
  }

  assert {
    condition     = aws_rds_cluster_instance.secondary["us-west-2/i1"].availability_zone == "us-west-2a" && aws_rds_cluster_instance.secondary["us-west-2/i2"].availability_zone == "us-west-2b" && alltrue([for instance in aws_rds_cluster_instance.secondary : instance.instance_class == "db.r6g.large" && instance.publicly_accessible == false && instance.region == "us-west-2"])
    error_message = "Secondary instances spread over the secondary's AZs, private, with the primary's class."
  }

  assert {
    condition     = keys(output.regional_endpoints) == ["eu-west-1", "us-east-1", "us-west-2"] && output.regional_endpoints["us-west-2"].endpoint == "orders-dev-ledger-us-west-2.cluster-mnopqrstuvwx.us-west-2.rds.amazonaws.com" && output.regional_endpoints["eu-west-1"].reader_endpoint == "orders-dev-ledger-eu-west-1.cluster-ro-yzabcdefghij.eu-west-1.rds.amazonaws.com"
    error_message = "regional_endpoints lists the primary and every secondary Region."
  }

  assert {
    condition     = contains(jsondecode(output.consumer_policy_json).Statement[0].Resource, "arn:aws:rds-db:us-west-2:111122223333:dbuser:cluster-SECONDARYUSWEST2ABCDEFGHIJ/ledger_app") && contains(jsondecode(output.consumer_policy_json).Statement[0].Resource, "arn:aws:rds-db:eu-west-1:111122223333:dbuser:cluster-SECONDARYEUWEST1ABCDEFGHIJ/ledger_app") && length(jsondecode(output.consumer_policy_json).Statement[0].Resource) == 3
    error_message = "rds-db:connect covers the IAM users on the primary and on every secondary."
  }

  assert {
    condition     = aws_rds_cluster.secondary["us-west-2"].tags["Name"] == "orders-dev-ledger-us-west-2" && aws_rds_cluster_instance.secondary["us-west-2/i2"].tags["Name"] == "orders-dev-ledger-us-west-2-i2" && aws_rds_cluster.secondary["us-west-2"].tags["ManagedBy"] == "Terraform"
    error_message = "Secondary resources carry the governance tags and override only Name."
  }
}

run "global_secondary_deletion_protection_follows" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [
        {
          region      = "us-west-2"
          kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
          network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
        },
        {
          region              = "eu-west-1"
          kms_key_arn         = "arn:aws:kms:eu-west-1:111122223333:key/2f6d5e9a-0b3c-4d4e-9f5a-7b8c9d0e1f2a"
          network             = { subnets = { a = "subnet-0aaaaaaaaaaaaaac1", b = "subnet-0bbbbbbbbbbbbbbd2" }, security_group_ids = ["sg-0123456789abcdef3"] }
          deletion_protection = true
        },
      ]
    }
    protection         = { deletion_protection = false }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  assert {
    condition     = aws_rds_cluster.secondary["us-west-2"].deletion_protection == false && aws_rds_cluster.secondary["eu-west-1"].deletion_protection == true && aws_rds_global_cluster.this[0].deletion_protection == false
    error_message = "null follows protection.deletion_protection; a secondary may be more protected than the primary."
  }

  assert {
    condition     = keys(aws_rds_cluster_instance.secondary) == ["eu-west-1/i1", "us-west-2/i1"]
    error_message = "instance_count defaults to 1."
  }
}

run "global_secondary_long_name" {
  command = plan

  variables {
    name = "a-very-long-component-name-that-pushes-the-identifier-past-the-limit"
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  assert {
    condition     = length(aws_rds_cluster.secondary["us-west-2"].cluster_identifier) <= 63 && endswith(aws_rds_cluster.secondary["us-west-2"].cluster_identifier, "-${substr(md5("orders-dev-a-very-long-component-name-that-pushes-the-identifier-past-the-limit"), 0, 5)}-us-west-2") && !strcontains(aws_rds_cluster.secondary["us-west-2"].cluster_identifier, "--")
    error_message = "A long secondary identifier keeps a prefix, the name hash and the Region within 63 characters."
  }

  assert {
    condition     = length(aws_rds_cluster_instance.secondary["us-west-2/i1"].identifier) <= 63 && endswith(aws_rds_cluster_instance.secondary["us-west-2/i1"].identifier, "-us-west-2-i1") && !strcontains(aws_rds_cluster_instance.secondary["us-west-2/i1"].identifier, "--")
    error_message = "A long secondary instance identifier keeps the Region and key within 63 characters."
  }

  assert {
    condition     = aws_rds_cluster.secondary["us-west-2"].cluster_identifier != aws_rds_cluster.this.cluster_identifier
    error_message = "Secondary and primary identifiers differ."
  }
}

# Joins an existing global cluster as primary, with a secondary.
run "global_existing" {
  state_key = "global"
  command   = plan

  variables {
    global = {
      cluster    = "existing"
      identifier = "orders-global"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  assert {
    condition     = aws_rds_cluster.this.global_cluster_identifier == "orders-global" && aws_rds_cluster.this.manage_master_user_password == null && length(data.aws_rds_global_cluster.this) == 1 && length(aws_rds_global_cluster.this) == 0
    error_message = "The cluster joins the existing global cluster with a write-only password; the module creates no global cluster."
  }

  assert {
    condition     = aws_rds_cluster.secondary["us-west-2"].global_cluster_identifier == "orders-global"
    error_message = "The secondary joins the existing global cluster."
  }

  assert {
    condition     = output.global_cluster_id == "orders-global" && output.global_cluster_arn == "arn:aws:rds::111122223333:global-cluster:orders-global" && output.global_endpoint == "orders-global.global-abcdefghij.global.rds.amazonaws.com"
    error_message = "Global outputs come from the existing global cluster."
  }
}

# O20: on a cluster that already exists, a new global.identifier is ignored (use create instead).
run "global_identifier_ignored_on_existing_cluster" {
  command = plan

  variables {
    global             = { cluster = "existing", identifier = "orders-global" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
    ha                 = { reader_count = 1 }
  }

  assert {
    condition     = aws_rds_cluster.this.global_cluster_identifier == null
    error_message = "ignore_changes keeps the existing cluster out of the global cluster; existing works at create only."
  }
}

# Turning create on for a cluster that already exists builds the global cluster around it.
run "global_create_on_existing_cluster" {
  command = plan

  variables {
    global             = { cluster = "create" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  assert {
    condition     = length(aws_rds_global_cluster.this) == 1 && aws_rds_cluster.this.global_cluster_identifier == null
    error_message = "The global cluster is created from the existing cluster, whose global_cluster_identifier stays ignored."
  }
}

# L5: the global cluster already has a writer elsewhere; the check warns.
run "global_existing_writer_warns" {
  state_key = "global"
  command   = plan

  variables {
    global             = { cluster = "existing", identifier = "orders-global" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_rds_global_cluster.this
    values = {
      arn               = "arn:aws:rds::111122223333:global-cluster:orders-global"
      engine            = "aurora-postgresql"
      engine_version    = "16.4"
      storage_encrypted = true
      members           = [{ db_cluster_arn = "arn:aws:rds:eu-west-1:111122223333:cluster:orders-dev-ledger-eu", is_writer = true }]
    }
  }

  expect_failures = [check.global_primary]
}

# Negative cases on var.global (G1 to G15) and the engine.

# G1
run "global_cluster_invalid_fails" {
  command = plan

  variables {
    global = { cluster = "global" }
  }

  expect_failures = [var.global]
}

# G2
run "global_existing_without_identifier_fails" {
  command = plan

  variables {
    global             = { cluster = "existing" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

run "global_identifier_invalid_fails" {
  command = plan

  variables {
    global             = { cluster = "existing", identifier = "orders--global" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

run "global_create_with_identifier_fails" {
  command = plan

  variables {
    global             = { cluster = "create", identifier = "orders-global" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

# G3
run "global_with_managed_password_fails" {
  command = plan

  variables {
    global   = { cluster = "create" }
    capacity = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

# G4
run "global_with_burstable_class_fails" {
  command = plan

  variables {
    global             = { cluster = "existing", identifier = "orders-global" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.t4g.medium" }
  }

  expect_failures = [var.global]
}

# G5
run "global_secondaries_without_global_fails" {
  command = plan

  variables {
    global = {
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
  }

  expect_failures = [var.global]
}

# G6
run "global_too_many_secondaries_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [
        for region in ["us-west-1", "us-west-2", "us-east-2", "eu-west-1", "eu-west-2", "eu-west-3", "eu-central-1", "eu-north-1", "ap-south-1", "ap-northeast-1", "ap-southeast-2"] : {
          region      = region
          kms_key_arn = "arn:aws:kms:${region}:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
          network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
        }
      ]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
    ha                 = { multi_az = false, reader_count = 0 }
  }

  expect_failures = [var.global]
}

# G7
run "global_secondary_region_invalid_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "US-WEST-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

# G8
run "global_duplicate_region_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [
        for index in range(2) : {
          region      = "us-west-2"
          kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
          network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
        }
      ]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

# G9
run "global_secondary_kms_alias_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:alias/orders-data"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

run "global_secondary_kms_null_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = null
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

# G10
run "global_secondary_kms_arn_other_region_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

run "global_secondary_kms_arn_other_account_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:444455556666:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

# G11
run "global_secondary_one_subnet_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

# G12
run "global_secondary_security_group_invalid_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["default"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

# G13
run "global_secondary_instance_count_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region         = "us-west-2"
        kms_key_arn    = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network        = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
        instance_count = 17
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

# G14
run "global_secondary_unprotected_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region              = "us-west-2"
        kms_key_arn         = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network             = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
        deletion_protection = false
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.global]
}

# G15
run "global_too_many_primary_readers_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [
        for region in ["us-west-2", "eu-west-1"] : {
          region      = region
          kms_key_arn = "arn:aws:kms:${region}:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
          network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
        }
      ]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
    ha                 = { reader_count = 14 }
  }

  expect_failures = [var.global]
}

# A standard RDS engine is rejected before any global setting applies.
run "global_with_rds_engine_fails" {
  command = plan

  variables {
    database           = { engine = "postgres", engine_version = "16.4" }
    global             = { cluster = "create" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.database]
}

# V13
run "global_unsupported_version_fails" {
  command = plan

  variables {
    global             = { cluster = "create" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_rds_engine_version.this
    values = {
      version_actual            = "16.4"
      parameter_group_family    = "aurora-postgresql16"
      exportable_log_types      = ["instance", "postgresql", "iam-db-auth-error"]
      supports_global_databases = false
    }
  }

  expect_failures = [data.aws_rds_engine_version.this]
}

# Late checks: the adopted global cluster (G16 to G18), the secondary provider and lookups (G19 to G21).

# G16
run "global_existing_other_engine_fails" {
  command = plan

  variables {
    global             = { cluster = "existing", identifier = "orders-global" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_rds_global_cluster.this
    values = {
      engine            = "aurora-mysql"
      engine_version    = "16.4"
      storage_encrypted = true
      members           = []
    }
  }

  expect_failures = [data.aws_rds_global_cluster.this]
}

# G17
run "global_existing_other_version_fails" {
  command = plan

  variables {
    global             = { cluster = "existing", identifier = "orders-global" }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_rds_global_cluster.this
    values = {
      engine            = "aurora-postgresql"
      engine_version    = "15.8"
      storage_encrypted = true
      members           = []
    }
  }

  expect_failures = [data.aws_rds_global_cluster.this]
}

# G18
run "global_existing_member_in_secondary_region_fails" {
  command = plan

  variables {
    global = {
      cluster    = "existing"
      identifier = "orders-global"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_rds_global_cluster.this
    values = {
      engine            = "aurora-postgresql"
      engine_version    = "16.4"
      storage_encrypted = true
      members           = [{ db_cluster_arn = "arn:aws:rds:us-west-2:111122223333:cluster:someone-else", is_writer = false }]
    }
  }

  expect_failures = [data.aws_rds_global_cluster.this]
}

# G19
run "global_secondary_other_account_provider_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_caller_identity.secondary
    values = {
      account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_caller_identity.secondary]
}

# G20
run "global_secondary_in_primary_region_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-east-1"
        kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_subnet.secondary["us-east-1/b"]
    values = {
      availability_zone = "us-east-1b"
      vpc_id            = "vpc-0fedcba9876543210"
    }
  }

  expect_failures = [data.aws_kms_key.secondary]
}

# G21
run "global_secondary_version_unsupported_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_rds_engine_version.secondary["us-west-2"]
    values = {
      version_actual            = "16.4"
      parameter_group_family    = "aurora-postgresql16"
      exportable_log_types      = ["instance", "postgresql", "iam-db-auth-error"]
      supports_global_databases = false
    }
  }

  expect_failures = [data.aws_rds_engine_version.secondary]
}

# Inline key check per secondary Region (standard 03 section 3.3).

run "global_secondary_kms_disabled_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_kms_key.secondary["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.secondary]
}

run "global_secondary_kms_aws_managed_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_kms_key.secondary["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.secondary]
}

run "global_secondary_kms_rsa_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_kms_key.secondary["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.secondary]
}

run "global_secondary_kms_wrong_usage_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_kms_key.secondary["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.secondary]
}

run "global_secondary_kms_other_account_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_kms_key.secondary["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.secondary]
}

run "global_secondary_kms_other_region_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_kms_key.secondary["us-west-2"]
    values = {
      arn            = "arn:aws:kms:us-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.secondary]
}

# Late network checks per secondary.
run "global_secondary_default_security_group_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_security_group.secondary["us-west-2/0"]
    values = {
      name   = "default"
      vpc_id = "vpc-0fedcba9876543210"
    }
  }

  expect_failures = [data.aws_security_group.secondary]
}

run "global_secondary_security_group_other_vpc_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_security_group.secondary["us-west-2/0"]
    values = {
      name   = "orders-dev-ledger-clients"
      vpc_id = "vpc-0999999999999999a"
    }
  }

  expect_failures = [data.aws_security_group.secondary]
}

run "global_secondary_subnets_two_vpcs_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_subnet.secondary["us-west-2/b"]
    values = {
      availability_zone = "us-west-2b"
      vpc_id            = "vpc-0999999999999999a"
    }
  }

  expect_failures = [aws_db_subnet_group.secondary]
}

run "global_secondary_subnets_one_az_fails" {
  command = plan

  variables {
    global = {
      cluster = "create"
      secondaries = [{
        region      = "us-west-2"
        kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
        network     = { subnets = { a = "subnet-0aaaaaaaaaaaaaab1", b = "subnet-0bbbbbbbbbbbbbbc2" }, security_group_ids = ["sg-0123456789abcdef2"] }
      }]
    }
    master_user        = { manage_password = false, password_wo_version = 1 }
    master_password_wo = "Str0ngPassw0rd"
    capacity           = { instance_class = "db.r6g.large" }
  }

  override_data {
    target = data.aws_subnet.secondary["us-west-2/b"]
    values = {
      availability_zone = "us-west-2a"
      vpc_id            = "vpc-0fedcba9876543210"
    }
  }

  expect_failures = [aws_db_subnet_group.secondary]
}

# ---------------------------------------------------------------------------------------------
# Associated roles and parameters
# ---------------------------------------------------------------------------------------------

run "associated_roles" {
  command = plan

  variables {
    associated_roles = {
      s3_import = { role_arn = "arn:aws:iam::111122223333:role/orders-dev-ledger-s3-import", feature_name = "s3Import" }
      s3_export = { role_arn = "arn:aws:iam::111122223333:role/orders-dev-ledger-s3-export", feature_name = "s3Export" }
    }
  }

  assert {
    condition     = toset(keys(aws_rds_cluster_role_association.this)) == toset(["s3_import", "s3_export"]) && aws_rds_cluster_role_association.this["s3_import"].feature_name == "s3Import" && aws_rds_cluster_role_association.this["s3_export"].role_arn == "arn:aws:iam::111122223333:role/orders-dev-ledger-s3-export"
    error_message = "Each associated role is one association keyed by its stable key."
  }

  assert {
    condition     = aws_rds_cluster.this.iam_roles == null || length(coalesce(aws_rds_cluster.this.iam_roles, [])) == 0
    error_message = "The cluster iam_roles argument is never set (it conflicts with the association resource)."
  }
}

run "parameters_merged" {
  command = plan

  variables {
    parameters = {
      "log_min_duration_statement" = { value = "500", apply_method = "immediate" }
      "shared_preload_libraries"   = { value = "pg_stat_statements" }
    }
  }

  assert {
    condition     = length(aws_rds_cluster_parameter_group.this.parameter) == 3 && one([for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.apply_method if parameter.name == "shared_preload_libraries"]) == "pending-reboot" && one([for parameter in aws_rds_cluster_parameter_group.this.parameter : parameter.apply_method if parameter.name == "log_min_duration_statement"]) == "immediate"
    error_message = "Caller parameters merge with the fixed TLS parameter; apply_method defaults to pending-reboot."
  }
}

# V24
run "parameters_reserved_fails" {
  command = plan

  variables {
    parameters = { "rds.force_ssl" = { value = "0" } }
  }

  expect_failures = [var.parameters]
}

run "parameters_reserved_case_fails" {
  command = plan

  variables {
    parameters = { "SSL_MIN_PROTOCOL_VERSION" = { value = "TLSv1.3" } }
  }

  expect_failures = [var.parameters]
}

# V25
run "parameters_apply_method_fails" {
  command = plan

  variables {
    parameters = { "work_mem" = { value = "65536", apply_method = "later" } }
  }

  expect_failures = [var.parameters]
}

run "parameters_name_invalid_fails" {
  command = plan

  variables {
    parameters = { "work mem" = { value = "65536" } }
  }

  expect_failures = [var.parameters]
}

# V26
run "associated_roles_too_many_fails" {
  command = plan

  variables {
    associated_roles = {
      r1 = { role_arn = "arn:aws:iam::111122223333:role/r1" }
      r2 = { role_arn = "arn:aws:iam::111122223333:role/r2" }
      r3 = { role_arn = "arn:aws:iam::111122223333:role/r3" }
      r4 = { role_arn = "arn:aws:iam::111122223333:role/r4" }
      r5 = { role_arn = "arn:aws:iam::111122223333:role/r5" }
      r6 = { role_arn = "arn:aws:iam::111122223333:role/r6" }
    }
  }

  expect_failures = [var.associated_roles]
}

run "associated_roles_not_role_arn_fails" {
  command = plan

  variables {
    associated_roles = { s3_import = { role_arn = "arn:aws:iam::111122223333:user/importer" } }
  }

  expect_failures = [var.associated_roles]
}

run "associated_roles_duplicate_fails" {
  command = plan

  variables {
    associated_roles = {
      one = { role_arn = "arn:aws:iam::111122223333:role/importer" }
      two = { role_arn = "arn:aws:iam::111122223333:role/importer" }
    }
  }

  expect_failures = [var.associated_roles]
}

run "associated_roles_feature_invalid_fails" {
  command = plan

  variables {
    associated_roles = { s3_import = { role_arn = "arn:aws:iam::111122223333:role/importer", feature_name = "s3 import" } }
  }

  expect_failures = [var.associated_roles]
}

run "associated_roles_other_account_fails" {
  command = plan

  variables {
    associated_roles = { s3_import = { role_arn = "arn:aws:iam::000000000000:role/importer", feature_name = "s3Import" } }
  }

  expect_failures = [aws_rds_cluster_role_association.this]
}

# ---------------------------------------------------------------------------------------------
# Identity and tags (V1 to V3)
# ---------------------------------------------------------------------------------------------

run "environment_invalid_fails" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "application_uppercase_fails" {
  command = plan

  variables {
    application = "Orders"
  }

  expect_failures = [var.application]
}

run "application_double_hyphen_fails" {
  command = plan

  variables {
    application = "orders--api"
  }

  expect_failures = [var.application]
}

run "name_trailing_hyphen_fails" {
  command = plan

  variables {
    name = "ledger-"
  }

  expect_failures = [var.name]
}

run "rendered_name_too_long_fails" {
  command = plan

  variables {
    name = "a${join("", [for index in range(230) : "b"])}"
  }

  expect_failures = [var.name]
}

run "tags_too_many_fails" {
  command = plan

  variables {
    tags = { for index in range(43) : "key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

# 42 caller keys plus an exact governance key give 46 tags in total, the limit (standard 12).
run "tags_at_limit" {
  command = plan

  variables {
    tags = merge({ for index in range(42) : "key${index}" => "value" }, { Name = "ignored" })
  }

  assert {
    condition     = length(aws_rds_cluster.this.tags) == 46 && aws_rds_cluster.this.tags["Name"] == "orders-dev-ledger"
    error_message = "At most 46 tags reach the cluster, governance tags included."
  }
}

run "tags_aws_prefix_fails" {
  command = plan

  variables {
    tags = { "AWS:Owner" = "platform" }
  }

  expect_failures = [var.tags]
}

run "tags_governance_case_variant_fails" {
  command = plan

  variables {
    tags = { name = "other" }
  }

  expect_failures = [var.tags]
}

run "tags_duplicate_ignoring_case_fails" {
  command = plan

  variables {
    tags = { Team = "a", team = "b" }
  }

  expect_failures = [var.tags]
}

run "tags_invalid_character_fails" {
  command = plan

  variables {
    tags = { "Team" = "ledger|payments" }
  }

  expect_failures = [var.tags]
}

# ---------------------------------------------------------------------------------------------
# Network (V5, V6, L2, L3)
# ---------------------------------------------------------------------------------------------

run "network_one_subnet_fails" {
  command = plan

  variables {
    network = {
      subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1" }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
  }

  expect_failures = [var.network]
}

run "network_subnet_label_invalid_fails" {
  command = plan

  variables {
    network = {
      subnets            = { A = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2" }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
  }

  expect_failures = [var.network]
}

run "network_subnet_id_invalid_fails" {
  command = plan

  variables {
    network = {
      subnets            = { a = "subnet-xyz", b = "subnet-0bbbbbbbbbbbbbbb2" }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
  }

  expect_failures = [var.network]
}

run "network_subnet_duplicate_fails" {
  command = plan

  variables {
    network = {
      subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0aaaaaaaaaaaaaaa1" }
      security_group_ids = ["sg-0123456789abcdef1"]
    }
  }

  expect_failures = [var.network]
}

run "network_no_security_group_fails" {
  command = plan

  variables {
    network = {
      subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2" }
      security_group_ids = []
    }
  }

  expect_failures = [var.network]
}

run "network_security_group_id_invalid_fails" {
  command = plan

  variables {
    network = {
      subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2" }
      security_group_ids = ["default"]
    }
  }

  expect_failures = [var.network]
}

run "network_security_group_duplicate_fails" {
  command = plan

  variables {
    network = {
      subnets            = { a = "subnet-0aaaaaaaaaaaaaaa1", b = "subnet-0bbbbbbbbbbbbbbb2" }
      security_group_ids = ["sg-0123456789abcdef1", "sg-0123456789abcdef1"]
    }
  }

  expect_failures = [var.network]
}

run "network_subnets_two_vpcs_fails" {
  command = plan

  override_data {
    target = data.aws_subnet.this["b"]
    values = { availability_zone = "us-east-1b", vpc_id = "vpc-0fedcba9876543210" }
  }

  expect_failures = [aws_db_subnet_group.this]
}

run "network_subnets_one_az_fails" {
  command = plan

  override_data {
    target = data.aws_subnet.this["b"]
    values = { availability_zone = "us-east-1a", vpc_id = "vpc-0123456789abcdef0" }
  }

  expect_failures = [aws_db_subnet_group.this]
}

run "network_default_security_group_fails" {
  command = plan

  override_data {
    target = data.aws_security_group.this["0"]
    values = { name = "default", vpc_id = "vpc-0123456789abcdef0" }
  }

  expect_failures = [data.aws_security_group.this]
}

run "network_security_group_other_vpc_fails" {
  command = plan

  override_data {
    target = data.aws_security_group.this["0"]
    values = { name = "orders-dev-ledger-clients", vpc_id = "vpc-0fedcba9876543210" }
  }

  expect_failures = [data.aws_security_group.this]
}

# ---------------------------------------------------------------------------------------------
# Database (V7)
# ---------------------------------------------------------------------------------------------

run "engine_invalid_fails" {
  command = plan

  variables {
    database = { engine = "postgres", engine_version = "16.4" }
  }

  expect_failures = [var.database]
}

run "engine_version_empty_fails" {
  command = plan

  variables {
    database = { engine_version = "" }
  }

  expect_failures = [var.database]
}

run "mysql_version_5_7_fails" {
  command = plan

  variables {
    database = { engine = "aurora-mysql", engine_version = "5.7.mysql_aurora.2.12.0" }
    capacity = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.database]
}

run "database_name_postgresql_invalid_fails" {
  command = plan

  variables {
    database = { engine_version = "16.4", database_name = "1ledger" }
  }

  expect_failures = [var.database]
}

run "database_name_mysql_invalid_fails" {
  command = plan

  variables {
    database = { engine = "aurora-mysql", engine_version = "8.0", database_name = "ledger_db" }
    capacity = { instance_class = "db.r6g.large" }
  }

  expect_failures = [var.database]
}

run "port_invalid_fails" {
  command = plan

  variables {
    database = { engine_version = "16.4", port = 80 }
  }

  expect_failures = [var.database]
}

# ---------------------------------------------------------------------------------------------
# Capacity (V14 to V16)
# ---------------------------------------------------------------------------------------------

run "capacity_class_invalid_fails" {
  command = plan

  variables {
    capacity = { instance_class = "r6g.large" }
  }

  expect_failures = [var.capacity]
}

run "capacity_serverless_with_provisioned_class_fails" {
  command = plan

  variables {
    capacity = { instance_class = "db.r6g.large", serverless = { max_acu = 32 } }
  }

  expect_failures = [var.capacity]
}

run "capacity_min_above_max_fails" {
  command = plan

  variables {
    capacity = { serverless = { min_acu = 8, max_acu = 4 } }
  }

  expect_failures = [var.capacity]
}

run "capacity_not_half_step_fails" {
  command = plan

  variables {
    capacity = { serverless = { min_acu = 0.75 } }
  }

  expect_failures = [var.capacity]
}

run "capacity_max_above_256_fails" {
  command = plan

  variables {
    capacity = { serverless = { max_acu = 384 } }
  }

  expect_failures = [var.capacity]
}

run "capacity_auto_pause_without_zero_min_fails" {
  command = plan

  variables {
    capacity = { serverless = { seconds_until_auto_pause = 600 } }
  }

  expect_failures = [var.capacity]
}

run "capacity_auto_pause_out_of_range_fails" {
  command = plan

  variables {
    capacity = { serverless = { min_acu = 0, seconds_until_auto_pause = 120 } }
  }

  expect_failures = [var.capacity]
}

run "capacity_auto_pause" {
  command = plan

  variables {
    capacity = { serverless = { min_acu = 0, max_acu = 4, seconds_until_auto_pause = 3600 }, storage_type = "aurora-iopt1" }
  }

  assert {
    condition     = aws_rds_cluster.this.serverlessv2_scaling_configuration[0].min_capacity == 0 && aws_rds_cluster.this.serverlessv2_scaling_configuration[0].seconds_until_auto_pause == 3600 && aws_rds_cluster.this.storage_type == "aurora-iopt1"
    error_message = "min_acu = 0 with seconds_until_auto_pause enables auto-pause; storage_type is passed."
  }
}

run "capacity_storage_type_invalid_fails" {
  command = plan

  variables {
    capacity = { storage_type = "gp3" }
  }

  expect_failures = [var.capacity]
}

# ---------------------------------------------------------------------------------------------
# Backup, maintenance, access (V18, V19, V23)
# ---------------------------------------------------------------------------------------------

run "backup_and_maintenance_windows" {
  command = plan

  variables {
    backup      = { retention_days = 35, preferred_window = "23:45-00:15", skip_final_snapshot = true, retain_automated_backups = false }
    maintenance = { preferred_window = "sun:23:45-mon:00:15", apply_immediately = true }
    protection  = { deletion_protection = false }
  }

  assert {
    condition     = aws_rds_cluster.this.backup_retention_period == 35 && aws_rds_cluster.this.preferred_backup_window == "23:45-00:15" && aws_rds_cluster.this.preferred_maintenance_window == "sun:23:45-mon:00:15"
    error_message = "Windows that wrap midnight and the week are accepted."
  }

  assert {
    condition     = aws_rds_cluster.this.skip_final_snapshot && aws_rds_cluster.this.final_snapshot_identifier == null && aws_rds_cluster.this.delete_automated_backups && aws_rds_cluster.this.deletion_protection == false
    error_message = "The caller can skip the final snapshot, drop automated backups and turn off deletion protection."
  }
}

run "backup_retention_zero_fails" {
  command = plan

  variables {
    backup = { retention_days = 0 }
  }

  expect_failures = [var.backup]
}

run "backup_retention_too_long_fails" {
  command = plan

  variables {
    backup = { retention_days = 36 }
  }

  expect_failures = [var.backup]
}

run "backup_window_format_fails" {
  command = plan

  variables {
    backup = { preferred_window = "3:00-4:00" }
  }

  expect_failures = [var.backup]
}

run "backup_window_too_short_fails" {
  command = plan

  variables {
    backup = { preferred_window = "03:00-03:20" }
  }

  expect_failures = [var.backup]
}

run "maintenance_window_format_fails" {
  command = plan

  variables {
    maintenance = { preferred_window = "Sun:04:00-Sun:05:00" }
  }

  expect_failures = [var.maintenance]
}

run "maintenance_window_too_short_fails" {
  command = plan

  variables {
    maintenance = { preferred_window = "sun:04:00-sun:04:10" }
  }

  expect_failures = [var.maintenance]
}

run "access_users_without_iam_auth_fails" {
  command = plan

  variables {
    access = { iam_auth_enabled = false, iam_db_users = ["app"] }
  }

  expect_failures = [var.access]
}

run "access_user_wildcard_fails" {
  command = plan

  variables {
    access = { iam_db_users = ["app*"] }
  }

  expect_failures = [var.access]
}

run "access_tls_invalid_fails" {
  command = plan

  variables {
    access = { tls_min_version = "TLSv1.1" }
  }

  expect_failures = [var.access]
}

run "access_tls13_on_postgresql_fails" {
  command = plan

  variables {
    access = { tls_min_version = "TLSv1.3" }
  }

  expect_failures = [var.access]
}

run "access_iam_auth_off" {
  command = plan

  variables {
    access = { iam_auth_enabled = false }
  }

  assert {
    condition     = aws_rds_cluster.this.iam_database_authentication_enabled == false
    error_message = "IAM database authentication can be turned off."
  }
}

# ---------------------------------------------------------------------------------------------
# Graph regression, built as apply graphs (plan alone never builds the destroy edges).
#
# graph_replace_and_shrink: a cluster replacement that keeps the parameter group, plus a removed
# reader and a removed export type, applies without a cycle. That is all it proves; it does not
# guard a particular wiring of the export list (a scratch probe on 1.16.0 with depends_on on
# module.log_group instead of the reference also passes it).
#
# Known failure, not testable here (a cycle is a graph error that expect_failures cannot catch): a
# change that replaces the parameter group (major version upgrade or engine switch) in the same
# apply as removing a reader and an export type reports
#   Cycle: aws_rds_cluster.this, module.log_group["<type>"]...(destroy), aws_rds_cluster_instance.this["i2"] (destroy)
# The plan succeeds; the apply fails. Any two of the three changes apply (scratch probe). The README
# tells callers to apply the parameter group change alone. graph_major_upgrade and
# graph_shrink_after_major_upgrade show that split order applies.
# ---------------------------------------------------------------------------------------------

run "graph_baseline" {
  command = apply

  variables {
    logging = { exports = ["postgresql", "instance"] }
  }
}

run "graph_replace_and_shrink" {
  command = apply

  variables {
    master_user = { username = "otheradmin" }
    ha          = { multi_az = false, reader_count = 0 }
    logging     = { exports = ["postgresql"] }
    alarms      = { create = true }
  }

  assert {
    condition     = keys(aws_rds_cluster_instance.this) == ["i1"] && keys(module.log_group) == ["postgresql"] && aws_rds_cluster.this.master_username == "otheradmin"
    error_message = "The apply replaces the cluster, drops i2 and the instance log group without a cycle."
  }
}

run "graph_major_baseline" {
  command = apply

  variables {
    logging = { exports = ["postgresql", "instance"] }
  }
}

run "graph_major_upgrade" {
  command = apply

  variables {
    database    = { engine_version = "17.4" }
    maintenance = { allow_major_version_upgrade = true }
    logging     = { exports = ["postgresql", "instance"] }
  }

  override_data {
    target = data.aws_rds_engine_version.this
    values = {
      version                   = "17.4"
      version_actual            = "17.4"
      parameter_group_family    = "aurora-postgresql17"
      exportable_log_types      = ["instance", "postgresql", "iam-db-auth-error"]
      supports_global_databases = true
    }
  }

  assert {
    condition     = aws_rds_cluster_parameter_group.this.family == "aurora-postgresql17" && aws_rds_cluster.this.db_cluster_parameter_group_name == "orders-dev-ledger-aurora-postgresql17" && keys(aws_rds_cluster_instance.this) == ["i1", "i2"]
    error_message = "The major upgrade alone replaces the parameter group and moves the cluster to it."
  }
}

run "graph_shrink_after_major_upgrade" {
  command = apply

  variables {
    database    = { engine_version = "17.4" }
    maintenance = { allow_major_version_upgrade = true }
    ha          = { multi_az = false, reader_count = 0 }
    logging     = { exports = ["postgresql"] }
  }

  override_data {
    target = data.aws_rds_engine_version.this
    values = {
      version                   = "17.4"
      version_actual            = "17.4"
      parameter_group_family    = "aurora-postgresql17"
      exportable_log_types      = ["instance", "postgresql", "iam-db-auth-error"]
      supports_global_databases = true
    }
  }

  assert {
    condition     = keys(aws_rds_cluster_instance.this) == ["i1"] && keys(module.log_group) == ["postgresql"]
    error_message = "In a later apply, removing the reader and the instance export applies without a cycle."
  }
}
