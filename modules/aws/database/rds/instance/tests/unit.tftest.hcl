variables {
  application        = "shop"
  environment        = "prod"
  name               = "orders"
  engine             = "postgres"
  engine_version     = "18"
  instance_class     = "db.r8g.large"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]
  kms_key_arn        = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  master_user        = { name = "dbadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "18.1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.cn-north-1.rds.amazonaws.com.cn"
      arn                      = "arn:aws-cn:rds:cn-north-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "18.1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws-cn:rds:cn-north-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.cn-north-1.rds.amazonaws.com.cn"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "cn-north-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws-cn:logs:cn-north-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws-cn:cloudwatch:cn-north-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws-cn:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws-cn:rds:cn-north-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "plain"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "12345678" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "18.1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "short"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "short" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "18.1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "slash"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "abcdefgh/1" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "18.1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "no_password_key"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"pass\":\"abcdefgh1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "18.1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "long"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "18.1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "ampersand"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "correct&horse1" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "18.1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "long31"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "18.1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "mysql"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "mysql"
      engine_version_actual    = "8.4.13"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "mysql9"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "mysql"
      engine_version_actual    = "9.7.4"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "old"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "17.4"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "old15"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "15.12"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "maria"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "11.8.5"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "oracle"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "19.0.0.0.ru-2026-07.rur-2026-07.r1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "oracle26"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "26.0.0.0.ru-2026-07.rur-2026-07.r1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "sql15"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "15.00.4435.7.v1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "sql"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "16.00.4325.4.v1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "sql17"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "17.00.4075.5.v1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "db2"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "12.1.4.0.sb00080714.r1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

mock_provider "aws" {
  alias = "awskey"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:111122223333:key/99999999-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  mock_ephemeral "aws_secretsmanager_secret_version" {
    defaults = { secret_string = "{\"password\":\"correct-horse-1\"}" }
  }

  mock_resource "aws_db_instance" {
    defaults = {
      address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
      arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
      resource_id              = "db-ABCDEFGHIJKL01234"
      engine                   = "postgres"
      engine_version_actual    = "18.1"
      username                 = "dbadmin"
      kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/99999999-1111-4111-8111-111111111111"
      availability_zone        = "us-east-1a"
      engine_lifecycle_support = "open-source-rds-extended-support"
    }
  }

  mock_resource "aws_db_proxy" {
    defaults = {
      arn      = "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0"
      endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    }
  }

  mock_resource "aws_db_proxy_default_target_group" {
    defaults = { name = "default" }
  }

  mock_resource "aws_db_subnet_group" {
    defaults = { region = "us-east-1" }
  }

  mock_resource "aws_db_option_group" {
    defaults = { name = "shop-prod-orders-mysql-20261224" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_db_instance_automated_backups_replication" {
    defaults = { id = "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123" }
  }

  mock_resource "aws_rds_integration" {
    defaults = { arn = "arn:aws:rds:us-east-1:111122223333:integration:11111111-1111-4111-8111-111111111111" }
  }
}

run "defaults" {
  command   = apply
  state_key = "defaults"

  assert {
    condition     = aws_db_instance.this.identifier == "shop-prod-orders" && aws_db_instance.this.engine == "postgres" && aws_db_instance.this.engine_version == "18" && aws_db_instance.this.instance_class == "db.r8g.large" && aws_db_instance.this.username == "dbadmin" && aws_db_instance.this.password_wo_version == 1 && aws_db_instance.this.port == 5432
    error_message = "The database must have the base name, the engine and the main user."
  }

  assert {
    condition     = aws_db_instance.this.password == null && aws_db_instance.this.manage_master_user_password == null
    error_message = "The password must never be in the state, and AWS must not make a secret."
  }

  assert {
    condition     = aws_db_instance.this.storage_encrypted && aws_db_instance.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_db_instance.this.performance_insights_kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "Disk and performance data must use your key."
  }

  assert {
    condition     = !aws_db_instance.this.publicly_accessible && aws_db_instance.this.network_type == "IPV4" && !aws_db_instance.this.multi_az && aws_db_instance.this.vpc_security_group_ids == toset(["sg-0a1b2c3d4e5f60001"])
    error_message = "The database is private, one copy, with your security group."
  }

  assert {
    condition     = aws_db_instance.this.deletion_protection && !aws_db_instance.this.skip_final_snapshot && aws_db_instance.this.final_snapshot_identifier == "shop-prod-orders-final" && !aws_db_instance.this.delete_automated_backups
    error_message = "Protection, last snapshot and kept backups are on."
  }

  assert {
    condition     = aws_db_instance.this.backup_retention_period == 7 && aws_db_instance.this.copy_tags_to_snapshot && aws_db_instance.this.backup_window != "" && length(aws_db_instance_automated_backups_replication.this) == 0
    error_message = "Backups stay 7 days and are not copied."
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 20 && aws_db_instance.this.max_allocated_storage == 40 && aws_db_instance.this.storage_type == "gp3" && !aws_db_instance.this.dedicated_log_volume && local.iops == null && local.throughput == null
    error_message = "The disk has 20 GB, may grow to 40 and gets no paid IOPS."
  }

  assert {
    condition     = aws_db_instance.this.iam_database_authentication_enabled && aws_db_instance.this.auto_minor_version_upgrade && !aws_db_instance.this.allow_major_version_upgrade && !aws_db_instance.this.apply_immediately
    error_message = "IAM login and minor updates are on, risky changes are off."
  }

  assert {
    condition     = aws_db_instance.this.engine_lifecycle_support == "open-source-rds-extended-support-disabled"
    error_message = "Paid extended support must be off."
  }

  assert {
    condition     = aws_db_instance.this.database_insights_mode == "standard" && aws_db_instance.this.performance_insights_enabled && aws_db_instance.this.performance_insights_retention_period == 7 && aws_db_instance.this.monitoring_interval == 0 && length(module.role) == 0
    error_message = "Only the free performance data is on."
  }

  assert {
    condition     = length(aws_db_instance.this.enabled_cloudwatch_logs_exports) == 0 && length(module.log_group) == 0 && length(output.alarm_arns) == 0 && length(aws_cloudwatch_event_rule.alert) == 0
    error_message = "Logs, alarms and alerts are off."
  }

  assert {
    condition     = aws_db_parameter_group.this.name == "shop-prod-orders-postgres-18" && aws_db_parameter_group.this.family == "postgres18" && { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { "rds.force_ssl" = ["1", "immediate"] }
    error_message = "The parameter group must force TLS."
  }

  assert {
    condition     = aws_db_subnet_group.this.name == "shop-prod-orders-sng" && aws_db_instance.this.db_subnet_group_name == "shop-prod-orders-sng" && length(aws_db_subnet_group.this.subnet_ids) == 2
    error_message = "The subnet group must have both subnets."
  }

  assert {
    condition     = length(aws_db_instance.replica) == 0 && length(aws_db_option_group.this) == 0 && length(aws_db_instance_role_association.this) == 0 && length(aws_rds_integration.this) == 0
    error_message = "No optional resource exists."
  }

  assert {
    condition     = aws_db_instance.this.tags == tomap({ Application = "shop", Environment = "prod", Name = "shop-prod-orders", ManagedBy = "Terraform" })
    error_message = "The governance tags must be there."
  }

  assert {
    condition     = output.id == "shop-prod-orders" && output.arn == "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders" && output.resource_id == "db-ABCDEFGHIJKL01234" && output.endpoint == "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com" && output.port == 5432 && output.connect_policy_json == null && output.backup_copy_arn == null && length(output.replica_endpoints) == 0
    error_message = "The outputs must name the database."
  }
}

run "nulls" {
  command   = apply
  state_key = "nulls"

  variables {
    license_model            = null
    options                  = null
    domain                   = null
    oracle                   = null
    sql_server               = null
    db2                      = null
    proxy                    = null
    instance_name            = null
    tags                     = null
    database_name            = null
    restore                  = null
    replica_of               = null
    port                     = null
    public_access            = null
    multi_az                 = null
    availability_zone        = null
    storage                  = null
    encryption               = null
    iam_login                = null
    iam_users                = null
    parameters               = null
    replicas                 = null
    backup_retention_days    = null
    backup_window            = null
    backup_copy              = null
    maintenance_window       = null
    updates                  = null
    deletion_protection      = null
    final_snapshot           = null
    ca_certificate           = null
    associated_roles         = null
    integrations             = null
    insights                 = null
    enhanced_monitoring      = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    logs                     = null
    alarms                   = null
    alerts                   = null
  }

  assert {
    condition     = aws_db_instance.this.identifier == "shop-prod-orders" && !aws_db_instance.this.multi_az && aws_db_instance.this.deletion_protection && aws_db_instance.this.allocated_storage == 20 && aws_db_instance.this.backup_retention_period == 7 && aws_db_instance.this.iam_database_authentication_enabled && length(module.log_group) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command   = apply
  state_key = "null_fields"

  variables {
    master_user         = { name = "dbadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", secret_version_id = null, password_version = null }
    storage             = { size_gb = null, max_size_gb = null, type = null, iops = null, throughput = null, dedicated_log_volume = null }
    replicas            = { reports = { instance_class = null, multi_az = null, availability_zone = null, deletion_protection = null } }
    updates             = { immediately = null, auto_minor = null, allow_major = null }
    insights            = null
    enhanced_monitoring = { interval_seconds = null }
    logs                = { create = null, types = null, retention_days = null, audit_events = null, audit_excluded_users = null }
    alarms              = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts              = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = null, enabled = null } }
  }

  assert {
    condition     = aws_db_instance.this.password_wo_version == 1 && aws_db_instance.this.allocated_storage == 20 && aws_db_instance.this.auto_minor_version_upgrade && aws_db_instance.replica["reports"].deletion_protection && !aws_db_instance.replica["reports"].multi_az && aws_db_instance.this.performance_insights_enabled && aws_cloudwatch_event_rule.alert["team"].state == "ENABLED"
    error_message = "null fields must use the defaults."
  }
}

run "mysql" {
  command   = apply
  state_key = "mysql"

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
  }

  assert {
    condition     = aws_db_instance.this.engine == "mysql" && aws_db_instance.this.port == 3306 && aws_db_parameter_group.this.family == "mysql8.4" && aws_db_parameter_group.this.name == "shop-prod-orders-mysql-8-4" && { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { require_secure_transport = ["1", "immediate"] }
    error_message = "MySQL must have its port, its family and force TLS."
  }

  assert {
    condition     = length(aws_db_option_group.this) == 1 && length(aws_db_option_group.this[0].option) == 0 && aws_db_option_group.this[0].skip_destroy && aws_db_instance.this.option_group_name == "shop-prod-orders-mysql-20261224"
    error_message = "MySQL has its own option group, empty without the audit log, and it stays when the database goes, because its backups need it."
  }
}

run "newest_mysql" {
  command   = apply
  state_key = "newest_mysql"

  providers = { aws = aws.mysql9 }

  variables {
    engine         = "mysql"
    engine_version = "9.7"
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "mysql9.7"
    error_message = "The family must have both parts of the version."
  }
}

run "mysql_minor_version" {
  command   = apply
  state_key = "mysql_minor_version"

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4.13"
    updates        = { auto_minor = false }
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "mysql8.4" && aws_db_instance.this.engine_version == "8.4.13" && !aws_db_instance.this.auto_minor_version_upgrade
    error_message = "A minor version works without automatic updates."
  }
}

run "postgres_minor_version" {
  command   = apply
  state_key = "postgres_minor_version"

  providers = { aws = aws.old }

  variables {
    engine_version = "17.7"
    updates        = { auto_minor = false }
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "postgres17"
    error_message = "The family has only the major version."
  }
}

run "oldest_postgres" {
  command   = apply
  state_key = "oldest_postgres"

  providers = { aws = aws.old15 }

  variables {
    engine_version = "15"
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "postgres15"
    error_message = "15 is the oldest version."
  }
}

run "own_names" {
  command   = apply
  state_key = "own_names"

  variables {
    name           = "orders-and-customers-and-all-other-things-of-the-shop-in-one-place"
    instance_name  = "a23456789012345678901234567890123456789012345678901234567890123"
    tags           = { Team = "orders", Name = "wrong" }
    database_name  = "Orders_1"
    port           = 1150
    public_access  = true
    ca_certificate = "rds-ca-ecc384-g1"
  }

  assert {
    condition     = aws_db_instance.this.identifier == "a23456789012345678901234567890123456789012345678901234567890123" && aws_db_instance.this.tags["Name"] == "shop-prod-orders-and-customers-and-all-other-things-of-the-shop-in-one-place" && aws_db_instance.this.tags["Team"] == "orders"
    error_message = "instance_name with 63 characters must reach the database, and the tag keeps the long name."
  }

  assert {
    condition     = aws_db_instance.this.db_name == "Orders_1" && aws_db_instance.this.port == 1150 && aws_db_instance.this.publicly_accessible && aws_db_instance.this.network_type == "IPV4" && aws_db_instance.this.ca_cert_identifier == "rds-ca-ecc384-g1"
    error_message = "The network inputs must reach the database."
  }
}

run "one_zone" {
  command   = apply
  state_key = "one_zone"

  variables {
    multi_az          = false
    availability_zone = "us-east-1b"
    port              = 65535
  }

  assert {
    condition     = !aws_db_instance.this.multi_az && aws_db_instance.this.availability_zone == "us-east-1b" && aws_db_instance.this.port == 65535
    error_message = "One zone must work with a chosen zone."
  }
}

run "aws_key" {
  command   = apply
  state_key = "aws_key"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = aws_db_instance.this.storage_encrypted && aws_db_instance.this.engine == "postgres" && length(data.aws_kms_key.this) == 0
    error_message = "The key of AWS must encrypt the disk."
  }
}

run "plain_password" {
  command   = apply
  state_key = "plain_password"

  providers = { aws = aws.plain }

  variables {
    master_user = { name = "dbadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", secret_version_id = "11111111-1111-4111-8111-111111111111", password_version = 2 }
  }

  assert {
    condition     = aws_db_instance.this.password_wo_version == 2
    error_message = "A secret with the password alone must work, and the version must reach the database."
  }
}

run "storage_below_400" {
  command   = apply
  state_key = "storage_below_400"

  variables {
    storage = { size_gb = 399 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 399 && aws_db_instance.this.max_allocated_storage == 798 && aws_db_instance.this.storage_type == "gp3" && local.iops == null && local.throughput == null
    error_message = "Below 400 GB there are no own IOPS."
  }
}

run "storage_from_400" {
  command   = apply
  state_key = "storage_from_400"

  variables {
    storage = { size_gb = 400 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 400 && aws_db_instance.this.max_allocated_storage == 800 && aws_db_instance.this.storage_type == "gp3" && aws_db_instance.this.iops == 12000 && aws_db_instance.this.storage_throughput == 500
    error_message = "From 400 GB the free IOPS must be sent, or a growing disk fails."
  }
}

run "storage_fast" {
  command   = apply
  state_key = "storage_fast"

  variables {
    storage = { size_gb = 1000, iops = 64000, throughput = 4000 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 1000 && aws_db_instance.this.max_allocated_storage == 2000 && aws_db_instance.this.storage_type == "gp3" && aws_db_instance.this.iops == 64000 && aws_db_instance.this.storage_throughput == 4000
    error_message = "The most IOPS and throughput of gp3 must work."
  }
}

run "storage_fast_mysql" {
  command   = apply
  state_key = "storage_fast_mysql"

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    storage        = { size_gb = 1000, iops = 40000 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 1000 && aws_db_instance.this.max_allocated_storage == 2000 && aws_db_instance.this.storage_type == "gp3" && aws_db_instance.this.iops == 40000 && aws_db_instance.this.storage_throughput == 625
    error_message = "MySQL needs more throughput above 32000 IOPS."
  }
}

run "storage_fast_postgres" {
  command   = apply
  state_key = "storage_fast_postgres"

  variables {
    storage = { size_gb = 1000, iops = 40000 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 1000 && aws_db_instance.this.max_allocated_storage == 2000 && aws_db_instance.this.storage_type == "gp3" && aws_db_instance.this.iops == 40000 && aws_db_instance.this.storage_throughput == 500
    error_message = "PostgreSQL keeps 500 MiB/s."
  }
}

run "storage_fixed" {
  command   = apply
  state_key = "storage_fixed"

  variables {
    storage = { size_gb = 65536, max_size_gb = 0 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 65536 && aws_db_instance.this.max_allocated_storage == 0 && aws_db_instance.this.storage_type == "gp3" && aws_db_instance.this.iops == 12000 && aws_db_instance.this.storage_throughput == 500
    error_message = "0 must turn growing off."
  }
}

run "storage_largest" {
  command   = apply
  state_key = "storage_largest"

  variables {
    storage = { size_gb = 65536 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 65536 && aws_db_instance.this.max_allocated_storage == 0 && aws_db_instance.this.storage_type == "gp3" && aws_db_instance.this.iops == 12000 && aws_db_instance.this.storage_throughput == 500
    error_message = "The largest disk cannot grow."
  }
}

run "storage_nearly_largest" {
  command   = apply
  state_key = "storage_nearly_largest"

  variables {
    storage = { size_gb = 40000 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 40000 && aws_db_instance.this.max_allocated_storage == 65536 && aws_db_instance.this.storage_type == "gp3" && aws_db_instance.this.iops == 12000 && aws_db_instance.this.storage_throughput == 500
    error_message = "The disk never grows above 65536."
  }
}

run "storage_own_maximum" {
  command   = apply
  state_key = "storage_own_maximum"

  variables {
    storage = { size_gb = 100, max_size_gb = 110 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 100 && aws_db_instance.this.max_allocated_storage == 110 && aws_db_instance.this.storage_type == "gp3" && local.iops == null && local.throughput == null
    error_message = "10 percent more is the least."
  }
}

run "storage_io2" {
  command   = apply
  state_key = "storage_io2"

  variables {
    storage = { size_gb = 256, max_size_gb = 0, type = "io2", iops = 256000, dedicated_log_volume = true }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 256 && aws_db_instance.this.max_allocated_storage == 0 && aws_db_instance.this.storage_type == "io2" && aws_db_instance.this.iops == 256000 && local.throughput == null && aws_db_instance.this.dedicated_log_volume
    error_message = "io2 must take 1000 IOPS for each GB and an own log disk."
  }
}

run "storage_io1" {
  command   = apply
  state_key = "storage_io1"

  variables {
    storage = { size_gb = 399, type = "io1", iops = 19950 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 399 && aws_db_instance.this.max_allocated_storage == 798 && aws_db_instance.this.storage_type == "io1" && aws_db_instance.this.iops == 19950 && local.throughput == null
    error_message = "io1 must take 50 IOPS for each GB."
  }
}

run "storage_smallest_io1" {
  command   = apply
  state_key = "storage_smallest_io1"

  variables {
    storage = { size_gb = 100, type = "io1", iops = 1000 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 100 && aws_db_instance.this.max_allocated_storage == 200 && aws_db_instance.this.storage_type == "io1" && aws_db_instance.this.iops == 1000 && local.throughput == null
    error_message = "100 GB and 1000 IOPS are the least."
  }
}

run "parameters_postgres" {
  command   = apply
  state_key = "parameters_postgres"

  variables {
    parameters = {
      max_connections            = "500"
      log_min_duration_statement = "1000"
      "pg_stat_statements.max"   = "10000"
    }
  }

  assert {
    condition     = { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { max_connections = ["500", "pending-reboot"], log_min_duration_statement = ["1000", "immediate"], "pg_stat_statements.max" = ["10000", "pending-reboot"], "rds.force_ssl" = ["1", "immediate"] }
    error_message = "Known parameters work at once, all others wait for a restart."
  }
}

run "parameters_mysql" {
  command   = apply
  state_key = "parameters_mysql"

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    parameters     = { performance_schema_digests_size = "5000", wait_timeout = "600", max_connections = "300" }
  }

  assert {
    condition     = { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { performance_schema_digests_size = ["5000", "pending-reboot"], wait_timeout = ["600", "immediate"], max_connections = ["300", "pending-reboot"], require_secure_transport = ["1", "immediate"] }
    error_message = "Known parameters of MySQL work at once, all others wait for a restart."
  }
}

run "connect_policy" {
  command   = apply
  state_key = "connect_policy"

  variables {
    iam_users = ["reports", "app"]
    replicas  = { reports = {} }
  }

  override_resource {
    target = aws_db_instance.replica
    values = { resource_id = "db-REPLICA" }
  }

  assert {
    condition     = jsondecode(output.connect_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "ConnectToDatabase", Effect = "Allow", Action = "rds-db:connect", Resource = ["arn:aws:rds-db:us-east-1:111122223333:dbuser:db-ABCDEFGHIJKL01234/app", "arn:aws:rds-db:us-east-1:111122223333:dbuser:db-ABCDEFGHIJKL01234/reports", "arn:aws:rds-db:us-east-1:111122223333:dbuser:db-REPLICA/app", "arn:aws:rds-db:us-east-1:111122223333:dbuser:db-REPLICA/reports"] }] }
    error_message = "The policy must name each user on each instance by its resource ID."
  }
}

run "no_iam_login" {
  command   = apply
  state_key = "no_iam_login"

  variables {
    iam_login = false
  }

  assert {
    condition     = !aws_db_instance.this.iam_database_authentication_enabled && output.connect_policy_json == null
    error_message = "IAM login must be off."
  }
}

run "options_on" {
  command   = apply
  state_key = "options"

  variables {
    updates               = { immediately = true }
    backup_retention_days = 35
    backup_window         = "02:00-02:30"
    maintenance_window    = "sun:23:30-mon:00:30"
    storage               = { size_gb = 400, max_size_gb = 1000 }
    replicas = {
      reports = { instance_class = "db.t4g.medium", multi_az = true, deletion_protection = false }
      search  = { availability_zone = "us-east-1c" }
    }
    backup_copy = { region = "us-west-2", kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111", retention_days = 14 }
    associated_roles = {
      s3Import = "arn:aws:iam::111122223333:role/orders-import"
      Lambda   = "arn:aws:iam::111122223333:role/orders-functions"
    }
    insights                 = "advanced"
    enhanced_monitoring      = { interval_seconds = 60 }
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/company-baseline"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/company-boundary"
    logs                     = { create = true, types = ["postgresql", "iam-db-auth-error"], retention_days = 30 }
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
      disabled      = ["write_latency", "search_cpu"]
      thresholds    = { connections = 400, memory = 1000000000, cpu = 70 }
    }
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = ["configuration_change", "failover"], enabled = false } }
  }

  override_data {
    target = data.aws_kms_key.this["copy"]
    values = { arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  assert {
    condition     = aws_db_instance.this.backup_retention_period == 35 && aws_db_instance.this.backup_window == "02:00-02:30" && aws_db_instance.this.maintenance_window == "sun:23:30-mon:00:30" && aws_db_instance.this.apply_immediately
    error_message = "Windows, backups and updates must reach the database."
  }

  assert {
    condition     = aws_db_instance.replica["reports"].identifier == "shop-prod-orders-reports" && aws_db_instance.replica["reports"].replicate_source_db == "shop-prod-orders" && aws_db_instance.replica["reports"].instance_class == "db.t4g.medium" && aws_db_instance.replica["reports"].multi_az && !aws_db_instance.replica["reports"].deletion_protection && aws_db_instance.replica["search"].instance_class == "db.r8g.large" && aws_db_instance.replica["search"].availability_zone == "us-east-1c" && aws_db_instance.replica["search"].deletion_protection
    error_message = "Each replica must have its own settings and follow the main one."
  }

  assert {
    condition     = alltrue([for replica in values(aws_db_instance.replica) : replica.storage_encrypted && replica.password_wo_version == null && replica.backup_retention_period == 0 && replica.skip_final_snapshot && replica.allocated_storage == 400 && replica.max_allocated_storage == 1000 && replica.iops == 12000 && replica.parameter_group_name == "shop-prod-orders-postgres-18" && !replica.publicly_accessible])
    error_message = "A replica takes no password, and has the disk and parameters of the main one."
  }

  assert {
    condition     = aws_db_instance.replica["search"].tags["Name"] == "shop-prod-orders-search" && keys(output.replica_endpoints) == tolist(["reports", "search"])
    error_message = "Replicas have an own tag and address."
  }

  assert {
    condition     = aws_db_instance_automated_backups_replication.this[0].region == "us-west-2" && aws_db_instance_automated_backups_replication.this[0].kms_key_id == "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_db_instance_automated_backups_replication.this[0].retention_period == 14 && aws_db_instance_automated_backups_replication.this[0].source_db_instance_arn == "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders" && output.backup_copy_arn == "arn:aws:rds:us-west-2:111122223333:auto-backup:ab-abc123"
    error_message = "The copy must be in the other Region, with the key there."
  }

  assert {
    condition     = { for feature, role in aws_db_instance_role_association.this : role.feature_name => [role.db_instance_identifier, role.role_arn] } == { Lambda = ["shop-prod-orders", "arn:aws:iam::111122223333:role/orders-functions"], s3Import = ["shop-prod-orders", "arn:aws:iam::111122223333:role/orders-import"] }
    error_message = "Each feature must get its role."
  }

  assert {
    condition     = aws_db_instance.this.database_insights_mode == "advanced" && aws_db_instance.this.performance_insights_retention_period == 465 && aws_db_instance.replica["reports"].database_insights_mode == "advanced" && aws_db_instance.replica["reports"].performance_insights_enabled
    error_message = "The advanced mode must reach all instances."
  }

  assert {
    condition     = aws_db_instance.this.monitoring_interval == 60 && aws_db_instance.this.monitoring_role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_db_instance.replica["search"].monitoring_role_arn == "arn:aws:iam::111122223333:role/mocked" && module.role[0].name == "shop-prod-orders-rds-monitoring-us-east-1"
    error_message = "All instances must use the role of the module."
  }

  assert {
    condition     = aws_db_instance.this.enabled_cloudwatch_logs_exports == toset(["postgresql", "iam-db-auth-error"]) && toset(keys(module.log_group)) == toset([for pair in setproduct(["shop-prod-orders", "shop-prod-orders-reports", "shop-prod-orders-search"], ["postgresql", "iam-db-auth-error"]) : "${pair[0]}/${pair[1]}"]) && module.log_group["shop-prod-orders-search/postgresql"].name == "/aws/rds/instance/shop-prod-orders-search/postgresql"
    error_message = "The log groups must exist for each instance and type."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(concat(["connections", "cpu", "free_storage", "memory", "read_latency", "transaction_ids"], [for key in ["connections", "cpu", "free_storage", "memory", "read_latency", "replica_lag", "surplus_credits", "transaction_ids"] : "reports_${key}"], [for key in ["connections", "free_storage", "memory", "read_latency", "replica_lag", "transaction_ids"] : "search_${key}"]))
    error_message = "Each instance must have its alarms, without the disabled ones."
  }

  assert {
    condition     = local.alarms["cpu"].threshold == 70 && local.alarms["cpu"].statistic == "Average" && local.alarms["free_storage"].threshold == 42949672960 && local.alarms["free_storage"].comparison_operator == "LessThanThreshold" && local.alarms["read_latency"].extended_statistic == "p90" && local.alarms["read_latency"].statistic == null && local.alarms["search_replica_lag"].dimensions == { DBInstanceIdentifier = "shop-prod-orders-search" }
    error_message = "Alarms must use the thresholds and the right instance."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["team"].name == "shop-prod-orders-rds-team" && aws_cloudwatch_event_rule.alert["team"].state == "DISABLED" && jsondecode(aws_cloudwatch_event_rule.alert["team"].event_pattern) == { source = ["aws.rds"], "detail-type" = ["RDS DB Instance Event"], detail = { SourceIdentifier = ["shop-prod-orders", "shop-prod-orders-reports", "shop-prod-orders-search"], EventCategories = ["configuration change", "failover"] } } && aws_cloudwatch_event_target.alert["team"].arn == "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
    error_message = "The alert must name only these instances and events."
  }
}

run "options_off" {
  command   = apply
  state_key = "options"

  assert {
    condition     = aws_db_instance.this.identifier == "shop-prod-orders" && aws_db_instance.this.resource_id == run.options_on.resource_id && length(aws_db_instance.replica) == 0 && length(module.log_group) == 0 && length(module.role) == 0 && length(output.alarm_arns) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_db_instance_automated_backups_replication.this) == 0 && length(aws_db_instance_role_association.this) == 0 && aws_db_instance.this.database_insights_mode == "standard"
    error_message = "All extras must go, and the database must stay."
  }
}

run "role_policy" {
  command   = apply
  state_key = "role_policy"

  variables {
    enhanced_monitoring = { interval_seconds = 1 }
  }

  assert {
    condition     = jsonencode(local.monitoring_statements) == jsonencode([{ Sid = "MakeLogGroup", Effect = "Allow", Action = ["logs:CreateLogGroup", "logs:PutRetentionPolicy"], Resource = "arn:aws:logs:us-east-1:111122223333:log-group:RDSOSMetrics" }, { Sid = "WriteLogStreams", Effect = "Allow", Action = ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:GetLogEvents", "logs:PutLogEvents"], Resource = "arn:aws:logs:us-east-1:111122223333:log-group:RDSOSMetrics:log-stream:*" }])
    error_message = "The role may only use the group of enhanced monitoring."
  }

  assert {
    condition     = join(",", local.monitoring_sources) == "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
    error_message = "Only this database may use the role."
  }
}

run "own_role" {
  command   = apply
  state_key = "own_role"

  variables {
    enhanced_monitoring = { interval_seconds = 5 }
    role                = { arn = "arn:aws:iam::111122223333:role/rds-monitoring" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_db_instance.this.monitoring_role_arn == "arn:aws:iam::111122223333:role/rds-monitoring"
    error_message = "Your role must be used."
  }
}

run "mysql_logs_on" {
  command   = apply
  state_key = "mysql"

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    logs           = { create = true, types = ["audit", "general", "slowquery", "error"] }
    replicas       = { reports = {} }
  }

  assert {
    condition     = { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { general_log = ["1", "immediate"], slow_query_log = ["1", "immediate"], log_output = ["FILE", "immediate"], require_secure_transport = ["1", "immediate"] }
    error_message = "The logs must get their parameters."
  }

  assert {
    condition     = aws_db_option_group.this[0].name_prefix == "shop-prod-orders-mysql-8-4-" && aws_db_option_group.this[0].major_engine_version == "8.4" && aws_db_instance.this.option_group_name == "shop-prod-orders-mysql-20261224" && aws_db_instance.replica["reports"].option_group_name == "shop-prod-orders-mysql-20261224"
    error_message = "The audit log needs the option group on all instances."
  }

  assert {
    condition     = { for setting in one(aws_db_option_group.this[0].option).option_settings : setting.name => setting.value } == { SERVER_AUDIT_EVENTS = "CONNECT,QUERY_DCL,QUERY_DDL", SERVER_AUDIT_EXCL_USERS = "rdsadmin" }
    error_message = "The audit log must have who logs in and what changes, without the user of AWS."
  }
}

run "mysql_logs_off" {
  command   = apply
  state_key = "mysql"

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
  }

  assert {
    condition     = aws_db_instance.this.option_group_name == "shop-prod-orders-mysql-20261224" && aws_db_instance.this.resource_id == run.mysql_logs_on.resource_id
    error_message = "Database and option group must stay."
  }

  assert {
    condition     = length(aws_db_option_group.this[0].option) == 0 && length(module.log_group) == 0
    error_message = "The audit log and the log groups must go."
  }

  assert {
    condition     = join(",", keys(local.parameters)) == "require_secure_transport"
    error_message = "The parameters of the logs must go."
  }
}

run "mysql_default_logs" {
  command   = apply
  state_key = "mysql_default_logs"

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    logs           = { create = true, audit_excluded_users = [], audit_events = ["QUERY"] }
  }

  assert {
    condition     = aws_db_instance.this.enabled_cloudwatch_logs_exports == toset(["error"])
    error_message = "MySQL sends errors by default."
  }
}

run "audit_all_users" {
  command   = apply
  state_key = "audit_all_users"

  providers = { aws = aws.mysql9 }

  variables {
    engine         = "mysql"
    engine_version = "9.7"
    logs           = { create = true, types = ["audit"], audit_excluded_users = [], audit_events = ["QUERY"] }
  }

  assert {
    condition     = { for setting in one(aws_db_option_group.this[0].option).option_settings : setting.name => setting.value } == { SERVER_AUDIT_EVENTS = "QUERY" }
    error_message = "Nobody is left out with an empty list."
  }
}

run "postgres_default_logs" {
  command   = apply
  state_key = "postgres_default_logs"

  variables {
    logs = { create = true, retention_days = 0 }
  }

  assert {
    condition     = aws_db_instance.this.enabled_cloudwatch_logs_exports == toset(["postgresql"])
    error_message = "PostgreSQL sends its log by default."
  }
}

run "integrations_postgres" {
  command   = apply
  state_key = "integrations_postgres"

  providers = { aws = aws.old }

  variables {
    engine_version = "17"
    parameters     = { max_replication_slots = "40" }
    integrations = {
      redshift = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: shop.orders" }
    }
  }

  assert {
    condition     = aws_rds_integration.this["redshift"].integration_name == "shop-prod-orders-redshift" && aws_rds_integration.this["redshift"].source_arn == "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders" && aws_rds_integration.this["redshift"].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_rds_integration.this["redshift"].data_filter == "include: shop.orders"
    error_message = "Each integration must have its target, filter and your key."
  }

  assert {
    condition     = { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { "rds.force_ssl" = ["1", "immediate"], "rds.logical_replication" = ["1", "pending-reboot"], "rds.replica_identity_full" = ["1", "pending-reboot"], max_replication_slots = ["40", "pending-reboot"], max_wal_senders = ["20", "pending-reboot"], session_replication_role = ["origin", "pending-reboot"], wal_sender_timeout = ["60000", "pending-reboot"] }
    error_message = "The integration must get the parameters that AWS asks for."
  }
}

run "integrations_mysql" {
  command   = apply
  state_key = "integrations_mysql"

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    parameters     = { binlog_row_image = "full" }
    integrations   = { lake = { target_arn = "arn:aws:glue:us-east-1:111122223333:catalog/orders" } }
  }

  assert {
    condition     = { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { binlog_format = ["ROW", "pending-reboot"], binlog_row_image = ["full", "pending-reboot"], require_secure_transport = ["1", "immediate"] }
    error_message = "MySQL needs the full binary log."
  }
}

run "small_mysql" {
  command   = apply
  state_key = "small_mysql"

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    instance_class = "db.t4g.micro"
    replicas       = { reports = { instance_class = "db.t4g.medium" } }
  }

  assert {
    condition     = !aws_db_instance.this.performance_insights_enabled && aws_db_instance.replica["reports"].performance_insights_enabled
    error_message = "AWS has no performance data for small MySQL instances, but for the larger replica."
  }
}

run "small_postgres" {
  command   = apply
  state_key = "small_postgres"

  variables {
    instance_class = "db.t4g.micro"
  }

  assert {
    condition     = aws_db_instance.this.performance_insights_enabled
    error_message = "PostgreSQL has performance data on every size."
  }
}

run "no_insights" {
  command   = apply
  state_key = "no_insights"

  variables {
    insights = "off"
  }

  assert {
    condition     = !aws_db_instance.this.performance_insights_enabled && aws_db_instance.this.database_insights_mode == "standard"
    error_message = "Performance data must be off."
  }
}

run "advanced_insights" {
  command   = apply
  state_key = "advanced_insights"

  variables {
    insights = "advanced"
  }

  assert {
    condition     = aws_db_instance.this.performance_insights_retention_period == 465
    error_message = "The advanced mode needs 465 days."
  }
}

run "no_protection" {
  command   = apply
  state_key = "no_protection"

  variables {
    deletion_protection   = false
    final_snapshot        = false
    backup_retention_days = 0
  }

  assert {
    condition     = !aws_db_instance.this.deletion_protection && aws_db_instance.this.skip_final_snapshot && aws_db_instance.this.final_snapshot_identifier == null && aws_db_instance.this.delete_automated_backups && aws_db_instance.this.backup_retention_period == 0
    error_message = "A database for tests must leave nothing behind."
  }
}

run "replica_of" {
  command   = apply
  state_key = "replica"

  variables {
    master_user = null
    replica_of  = { arn = "arn:aws:rds:eu-central-1:111122223333:db:shop-prod-orders" }
    storage     = { size_gb = 100 }
    alarms      = { create = true }
  }

  assert {
    condition     = aws_db_instance.this.replicate_source_db == "arn:aws:rds:eu-central-1:111122223333:db:shop-prod-orders" && aws_db_instance.this.kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_db_instance.this.password_wo_version == null && aws_db_instance.this.skip_final_snapshot && aws_db_instance.this.final_snapshot_identifier == null && aws_db_instance.this.deletion_protection
    error_message = "A replica of another Region has your key here, no password and no last snapshot."
  }

  assert {
    condition     = contains(keys(output.alarm_arns), "replica_lag")
    error_message = "A replica must have the alarm for its delay."
  }
}

run "refuses_promotion_with_wrong_user" {
  command   = plan
  state_key = "replica"

  variables {
    storage     = { size_gb = 100 }
    master_user = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  }

  expect_failures = [aws_db_instance.this]
}

run "replica_of_keeps_its_source" {
  command   = plan
  state_key = "replica"

  variables {
    master_user = null
    replica_of  = { arn = "arn:aws:rds:eu-central-1:111122223333:db:shop-prod-orders" }
    storage     = { size_gb = 100 }
  }

  assert {
    condition     = aws_db_instance.this.replicate_source_db == "arn:aws:rds:eu-central-1:111122223333:db:shop-prod-orders"
    error_message = "The same source must be fine."
  }
}

run "promoted" {
  command   = apply
  state_key = "replica"

  variables {
    storage = { size_gb = 100 }
  }

  expect_failures = [check.extended_support]

  assert {
    condition     = aws_db_instance.this.replicate_source_db == null && aws_db_instance.this.username == "dbadmin" && aws_db_instance.this.password_wo_version == 1 && !aws_db_instance.this.skip_final_snapshot && aws_db_instance.this.resource_id == run.replica_of.resource_id
    error_message = "Without replica_of the same database must become an own one."
  }
}

run "restore_snapshot" {
  command   = apply
  state_key = "restored"

  variables {
    restore = { snapshot_id = "orders-2026" }
    storage = { size_gb = 100 }
  }

  assert {
    condition     = aws_db_instance.this.snapshot_identifier == "orders-2026" && length(aws_db_instance.this.restore_to_point_in_time) == 0 && aws_db_instance.this.password_wo_version == 1 && aws_db_instance.this.username == "dbadmin" && aws_db_instance.this.allocated_storage == 100
    error_message = "The database must come from the snapshot, with the password of your secret."
  }
}

run "refuses_other_key_after_restore" {
  command   = plan
  state_key = "restored"

  variables {
    restore     = { snapshot_id = "orders-2026" }
    storage     = { size_gb = 100 }
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"
  }

  override_data {
    target = data.aws_kms_key.this["database"]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [aws_db_instance.this]
}

run "restore_changed_later" {
  command   = plan
  state_key = "restored"

  variables {
    restore = { source_instance = "shop-prod-old" }
    storage = { size_gb = 100 }
  }

  assert {
    condition     = aws_db_instance.this.snapshot_identifier == "orders-2026" && length(aws_db_instance.this.restore_to_point_in_time) == 0
    error_message = "A later change of restore must do nothing."
  }
}

run "restore_ends" {
  command   = apply
  state_key = "restored"

  variables {
    storage = { size_gb = 100 }
  }

  assert {
    condition     = aws_db_instance.this.identifier == "shop-prod-orders" && aws_db_instance.this.resource_id == run.restore_snapshot.resource_id
    error_message = "Taking restore away must keep the database."
  }
}

run "restore_shared_snapshot_with_old_password" {
  command   = apply
  state_key = "restore_shared_snapshot_with_old_password"

  variables {
    restore     = { snapshot_id = "arn:aws:rds:us-east-1:444455556666:snapshot:orders-2026" }
    storage     = { size_gb = 110 }
    master_user = null
  }

  assert {
    condition     = aws_db_instance.this.password_wo_version == null && aws_db_instance.this.allocated_storage == 110
    error_message = "A restore may keep the old password and have a larger disk."
  }
}

run "restore_instance" {
  command   = apply
  state_key = "restore_instance"

  variables {
    restore = { source_instance = "shop-prod-old" }
  }

  assert {
    condition     = aws_db_instance.this.restore_to_point_in_time[0].source_db_instance_identifier == "shop-prod-old" && aws_db_instance.this.restore_to_point_in_time[0].use_latest_restorable_time
    error_message = "The restore must name its source and time."
  }
}

run "restore_resource" {
  command   = apply
  state_key = "restore_resource"

  variables {
    restore = { source_resource_id = "db-ABC123", time = "2026-12-24T10:00:00Z" }
  }

  assert {
    condition     = aws_db_instance.this.restore_to_point_in_time[0].source_dbi_resource_id == "db-ABC123" && aws_db_instance.this.restore_to_point_in_time[0].restore_time == "2026-12-24T10:00:00Z" && aws_db_instance.this.restore_to_point_in_time[0].use_latest_restorable_time == null
    error_message = "The restore must name its source and time."
  }
}

run "restore_backup" {
  command   = apply
  state_key = "restore_backup"

  variables {
    restore = { automated_backup_arn = "arn:aws:rds:us-east-1:111122223333:auto-backup:ab-abc123" }
  }

  assert {
    condition     = aws_db_instance.this.restore_to_point_in_time[0].source_db_instance_automated_backups_arn == "arn:aws:rds:us-east-1:111122223333:auto-backup:ab-abc123" && aws_db_instance.this.restore_to_point_in_time[0].use_latest_restorable_time
    error_message = "The restore must name its source and time."
  }
}

run "running" {
  command   = apply
  state_key = "running"

  variables {
    database_name = "orders"
  }

  assert {
    condition     = aws_db_instance.this.db_name == "orders"
    error_message = "The database for the next runs."
  }
}

run "running_again" {
  command   = plan
  state_key = "running"

  variables {
    database_name     = "orders"
    storage           = { size_gb = 50 }
    multi_az          = false
    availability_zone = "us-east-1a"
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 50 && aws_db_instance.this.resource_id == run.running.resource_id
    error_message = "Its own zone and a larger disk must be fine."
  }
}

run "running_keeps_an_old_name" {
  command   = plan
  state_key = "running"

  variables {
    name          = "other"
    instance_name = "shop-prod-orders"
  }

  assert {
    condition     = aws_db_instance.this.identifier == "shop-prod-orders" && aws_db_instance.this.tags["Name"] == "shop-prod-other"
    error_message = "instance_name must keep the database when the other names change."
  }
}

run "refuses_running_other_name" {
  command   = plan
  state_key = "running"

  variables {
    name = "other"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_key" {
  command   = plan
  state_key = "running"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"
  }

  override_data {
    target = data.aws_kms_key.this["database"]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_aws_key" {
  command   = plan
  state_key = "running"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_user" {
  command   = plan
  state_key = "running"

  variables {
    master_user = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_database_name" {
  command   = plan
  state_key = "running"

  variables {
    database_name = "shop"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_engine" {
  command   = plan
  state_key = "running"

  variables {
    engine         = "mysql"
    engine_version = "8.4"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_zone" {
  command   = plan
  state_key = "running"

  variables {
    multi_az          = false
    availability_zone = "us-east-1b"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_name_and_key" {
  command   = plan
  state_key = "running"

  variables {
    name        = "other"
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"
  }

  override_data {
    target = data.aws_kms_key.this["database"]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_name_and_user" {
  command   = plan
  state_key = "running"

  variables {
    name        = "other"
    master_user = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_name_and_engine" {
  command   = plan
  state_key = "running"

  variables {
    name           = "other"
    engine         = "mysql"
    engine_version = "8.4"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_name_and_database_name" {
  command   = plan
  state_key = "running"

  variables {
    name          = "other"
    database_name = "shop"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_running_other_everything" {
  command   = plan
  state_key = "running"

  variables {
    name           = "other"
    kms_key_arn    = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"
    engine         = "mysql"
    engine_version = "8.4"
    database_name  = "shop"
    master_user    = { name = "root1", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  }

  override_data {
    target = data.aws_kms_key.this["database"]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [aws_db_instance.this]
}

run "made_with_aws_key" {
  command   = apply
  state_key = "awskey"

  providers = { aws = aws.awskey }

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = terraform_data.created.output.encryption == "aws_key"
    error_message = "The kind of key must be remembered."
  }
}

run "refuses_own_key_after_aws_key" {
  command   = plan
  state_key = "awskey"

  variables {
    port = 5432
  }

  expect_failures = [aws_db_instance.this]
}

run "old_version" {
  command   = apply
  state_key = "old"

  providers = { aws = aws.old }

  variables {
    engine_version = "17"
  }

  assert {
    condition     = aws_db_instance.this.engine_version == "17"
    error_message = "The database for the next runs."
  }
}

run "refuses_major_upgrade" {
  command   = plan
  state_key = "old"

  providers = { aws = aws.old }

  variables {
    port = 5432
  }

  expect_failures = [aws_db_instance.this]
}

run "major_upgrade_with_replicas" {
  command   = plan
  state_key = "old"

  providers = { aws = aws.old }

  variables {
    updates  = { allow_major = true, immediately = true }
    replicas = { reports = {} }
  }

  assert {
    condition     = aws_db_instance.this.allow_major_version_upgrade && aws_db_instance.this.apply_immediately && aws_db_parameter_group.this.family == "postgres18"
    error_message = "PostgreSQL upgrades the replicas together with the main one."
  }
}

run "refuses_minor_upgrade_with_replicas" {
  command   = plan
  state_key = "old"

  providers = { aws = aws.old }

  variables {
    engine_version = "17.7"
    updates        = { auto_minor = false }
    replicas       = { reports = {} }
  }

  expect_failures = [aws_db_instance.this]
}

run "minor_upgrade" {
  command   = plan
  state_key = "old"

  providers = { aws = aws.old }

  variables {
    engine_version = "17.7"
    updates        = { auto_minor = false }
  }

  assert {
    condition     = aws_db_instance.this.engine_version == "17.7"
    error_message = "A minor upgrade without replicas must work."
  }
}

run "replica_exists" {
  command   = apply
  state_key = "replicas"

  variables {
    replicas = { reports = {} }
  }

  assert {
    condition     = aws_db_instance.replica["reports"].identifier == "shop-prod-orders-reports"
    error_message = "The replica for the next run."
  }
}

run "replica_stays" {
  command   = plan
  state_key = "replicas"

  variables {
    replicas = { reports = {} }
  }

  assert {
    condition     = aws_db_instance.replica["reports"].replicate_source_db == "shop-prod-orders"
    error_message = "A second plan must keep the replica."
  }
}

run "refuses_restored_without_encryption" {
  command = plan

  variables {
    restore = { snapshot_id = "old" }
  }

  override_resource {
    target          = aws_db_instance.this
    override_during = plan
    values          = { kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222", username = "dbadmin" }
  }

  expect_failures = [aws_db_instance.this]
}

run "windows_next_to_each_other" {
  command = plan

  variables {
    backup_window      = "23:30-00:30"
    maintenance_window = "mon:00:30-mon:01:00"
  }

  assert {
    condition     = aws_db_instance.this.backup_window == "23:30-00:30"
    error_message = "Windows may touch and go over midnight."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  providers = { aws = aws.china }

  variables {
    kms_key_arn         = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    master_user         = { name = "dbadmin", secret_arn = "arn:aws-cn:secretsmanager:cn-north-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
    iam_users           = ["app"]
    enhanced_monitoring = { interval_seconds = 60 }
  }

  assert {
    condition     = jsondecode(output.connect_policy_json).Statement[0].Resource == ["arn:aws-cn:rds-db:cn-north-1:111122223333:dbuser:db-ABCDEFGHIJKL01234/app"] && local.monitoring_group == "arn:aws-cn:logs:cn-north-1:111122223333:log-group:RDSOSMetrics"
    error_message = "ARNs must use the partition of China."
  }
}

run "refuses_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "refuses_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "refuses_name" {
  command = plan

  variables {
    name = "orders-"
  }

  expect_failures = [var.name]
}

run "refuses_engine" {
  command = plan

  variables {
    engine = "aurora"
  }

  expect_failures = [var.engine]
}

run "refuses_instance_name" {
  command = plan

  variables {
    instance_name = "-orders"
  }

  expect_failures = [var.instance_name]
}

run "refuses_long_base_name" {
  command = plan

  variables {
    name          = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    instance_name = "orders"
  }

  expect_failures = [var.name]
}

run "refuses_long_name" {
  command = plan

  variables {
    name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.instance_name]
}

run "refuses_double_hyphen" {
  command = plan

  variables {
    instance_name = "orders--db"
  }

  expect_failures = [var.instance_name]
}

run "refuses_many_tags" {
  command = plan

  variables {
    tags = { t0 = "x", t1 = "x", t2 = "x", t3 = "x", t4 = "x", t5 = "x", t6 = "x", t7 = "x", t8 = "x", t9 = "x", t10 = "x", t11 = "x", t12 = "x", t13 = "x", t14 = "x", t15 = "x", t16 = "x", t17 = "x", t18 = "x", t19 = "x", t20 = "x", t21 = "x", t22 = "x", t23 = "x", t24 = "x", t25 = "x", t26 = "x", t27 = "x", t28 = "x", t29 = "x", t30 = "x", t31 = "x", t32 = "x", t33 = "x", t34 = "x", t35 = "x", t36 = "x", t37 = "x", t38 = "x", t39 = "x", t40 = "x", t41 = "x", t42 = "x", t43 = "x", t44 = "x", t45 = "x", t46 = "x" }
  }

  expect_failures = [var.tags]
}

run "refuses_aws_tag" {
  command = plan

  variables {
    tags = { "aws:x" = "y" }
  }

  expect_failures = [var.tags]
}

run "refuses_rds_tag" {
  command = plan

  variables {
    tags = { "rds:x" = "y" }
  }

  expect_failures = [var.tags]
}

run "refuses_version_words" {
  command = plan

  variables {
    engine_version = "latest"
  }

  expect_failures = [var.engine_version]
}

run "refuses_old_postgres" {
  command = plan

  variables {
    engine_version = "14"
  }

  expect_failures = [var.engine_version]
}

run "refuses_old_mysql" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8.0"
  }

  expect_failures = [var.engine_version]
}

run "refuses_preview_mysql" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "9.4"
  }

  expect_failures = [var.engine_version]
}

run "refuses_half_mysql_version" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8"
  }

  expect_failures = [var.engine_version]
}

run "refuses_minor_with_auto" {
  command = plan

  variables {
    engine_version = "17.7"
  }

  expect_failures = [var.updates]
}

run "refuses_minor_with_auto_mysql" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8.4.13"
  }

  expect_failures = [var.updates]
}

run "refuses_class_words" {
  command = plan

  variables {
    instance_class = "r8g.large"
  }

  expect_failures = [var.instance_class]
}

run "refuses_old_class" {
  command = plan

  variables {
    instance_class = "db.m4.large"
  }

  expect_failures = [var.instance_class]
}

run "refuses_database_name" {
  command = plan

  variables {
    database_name = "1orders"
  }

  expect_failures = [var.database_name]
}

run "refuses_database_name_with_restore" {
  command = plan

  variables {
    database_name = "orders"
    restore       = { source_instance = "old" }
  }

  expect_failures = [var.database_name]
}

run "refuses_no_master_user" {
  command = plan

  variables {
    master_user = null
  }

  expect_failures = [var.master_user]
}

run "refuses_master_user_with_replica" {
  command = plan

  variables {
    replica_of = { arn = "arn:aws:rds:eu-central-1:111122223333:db:shop-prod-orders" }
  }

  expect_failures = [var.master_user]
}

run "refuses_master_name" {
  command = plan

  variables {
    master_user = { name = "a2345678901234567", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  }

  expect_failures = [var.master_user]
}

run "refuses_secret_name" {
  command = plan

  variables {
    master_user = { name = "dbadmin", secret_arn = "my-secret" }
  }

  expect_failures = [var.master_user]
}

run "refuses_secret_version" {
  command = plan

  variables {
    master_user = { name = "dbadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", secret_version_id = "1" }
  }

  expect_failures = [var.master_user]
}

run "refuses_password_version" {
  command = plan

  variables {
    master_user = { name = "dbadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", password_version = 0 }
  }

  expect_failures = [var.master_user]
}

run "refuses_secret_of_other_region" {
  command = plan

  variables {
    master_user = { name = "dbadmin", secret_arn = "arn:aws:secretsmanager:us-west-2:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "refuses_password_short" {
  command = plan

  providers = { aws = aws.short }

  variables {
    port = 5432
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "refuses_password_slash" {
  command = plan

  providers = { aws = aws.slash }

  variables {
    port = 5432
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "refuses_password_no_password_key" {
  command = plan

  providers = { aws = aws.no_password_key }

  variables {
    port = 5432
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "refuses_password_too_long_for_mysql" {
  command = plan

  providers = { aws = aws.long }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "long_password_postgres" {
  command = plan

  providers = { aws = aws.long }

  variables {
    port = 5432
  }

  assert {
    condition     = aws_db_instance.this.port == 5432
    error_message = "PostgreSQL takes a password of 42 characters."
  }
}

run "refuses_empty_restore" {
  command = plan

  variables {
    restore = {}
  }

  expect_failures = [var.restore]
}

run "refuses_two_restores" {
  command = plan

  variables {
    restore = { source_instance = "old", snapshot_id = "old" }
  }

  expect_failures = [var.restore]
}

run "refuses_restore_time_words" {
  command = plan

  variables {
    restore = { source_instance = "old", time = "yesterday" }
  }

  expect_failures = [var.restore]
}

run "refuses_restore_time_with_snapshot" {
  command = plan

  variables {
    restore = { snapshot_id = "old", time = "2026-12-24T10:00:00Z" }
  }

  expect_failures = [var.restore]
}

run "refuses_restore_form" {
  command = plan

  variables {
    restore = { source_resource_id = "orders" }
  }

  expect_failures = [var.restore]
}

run "refuses_restore_with_replica" {
  command = plan

  variables {
    master_user = null
    restore     = { snapshot_id = "old" }
    replica_of  = { arn = "arn:aws:rds:eu-central-1:111122223333:db:shop-prod-orders" }
  }

  expect_failures = [var.restore]
}

run "refuses_replica_of_name" {
  command = plan

  variables {
    master_user = null
    replica_of  = { arn = "orders" }
  }

  expect_failures = [var.replica_of]
}

run "refuses_subnet_words" {
  command = plan

  variables {
    subnet_ids = ["a", "b"]
  }

  expect_failures = [var.subnet_ids]
}

run "refuses_one_subnet" {
  command = plan

  variables {
    subnet_ids = ["subnet-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.subnet_ids]
}

run "refuses_no_security_group" {
  command = plan

  variables {
    security_group_ids = []
  }

  expect_failures = [var.security_group_ids]
}

run "refuses_security_group_twice" {
  command = plan

  variables {
    security_group_ids = ["sg-0a1b2c3d4e5f60001", "sg-0a1b2c3d4e5f60001"]
  }

  expect_failures = [var.security_group_ids]
}

run "refuses_low_port" {
  command = plan

  variables {
    port = 1149
  }

  expect_failures = [var.port]
}

run "refuses_high_port" {
  command = plan

  variables {
    port = 65536
  }

  expect_failures = [var.port]
}

run "second_zone" {
  command = plan

  variables {
    multi_az = true
  }

  assert {
    condition     = aws_db_instance.this.multi_az
    error_message = "multi_az = true must keep a second copy in another zone."
  }
}

run "refuses_zone_words" {
  command = plan

  variables {
    multi_az          = false
    availability_zone = "a"
  }

  expect_failures = [var.availability_zone]
}

run "refuses_zone_with_multi_az" {
  command = plan

  variables {
    multi_az          = true
    availability_zone = "us-east-1a"
  }

  expect_failures = [var.availability_zone]
}

run "refuses_storage_type" {
  command = plan

  variables {
    storage = { type = "gp2" }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_small" {
  command = plan

  variables {
    storage = { size_gb = 19 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_small_io2" {
  command = plan

  variables {
    storage = { size_gb = 99, type = "io2", iops = 1000 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_large" {
  command = plan

  variables {
    storage = { size_gb = 65537 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_maximum" {
  command = plan

  variables {
    storage = { size_gb = 100, max_size_gb = 109 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_high_maximum" {
  command = plan

  variables {
    storage = { max_size_gb = 65537 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_io2_without_iops" {
  command = plan

  variables {
    storage = { size_gb = 100, type = "io2" }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_io2_throughput" {
  command = plan

  variables {
    storage = { size_gb = 100, type = "io2", iops = 1000, throughput = 500 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_gp3_iops_small" {
  command = plan

  variables {
    storage = { size_gb = 399, iops = 12000 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_gp3_low_iops" {
  command = plan

  variables {
    storage = { size_gb = 400, iops = 11999 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_gp3_high_iops" {
  command = plan

  variables {
    storage = { size_gb = 400, iops = 64001 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_low_throughput" {
  command = plan

  variables {
    storage = { size_gb = 400, throughput = 499 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_high_throughput" {
  command = plan

  variables {
    storage = { size_gb = 400, throughput = 3001 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_io1_ratio" {
  command = plan

  variables {
    storage = { size_gb = 100, type = "io1", iops = 5001 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_io1_small_iops" {
  command = plan

  variables {
    storage = { size_gb = 399, type = "io1", iops = 19951 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_io2_low_iops" {
  command = plan

  variables {
    storage = { size_gb = 100, type = "io2", iops = 999 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_io2_ratio" {
  command = plan

  variables {
    storage = { size_gb = 200, type = "io2", iops = 200001 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_growth_ratio" {
  command = plan

  variables {
    storage = { size_gb = 2000, type = "io2", iops = 1000 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_log_volume" {
  command = plan

  variables {
    storage = { dedicated_log_volume = true }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_mysql_throughput" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    storage        = { size_gb = 1000, iops = 40000, throughput = 624 }
  }

  expect_failures = [var.storage]
}

run "refuses_encryption" {
  command = plan

  variables {
    encryption  = "off"
    kms_key_arn = null
  }

  expect_failures = [var.encryption]
}

run "refuses_key_alias" {
  command = plan

  variables {
    kms_key_arn = "alias/orders"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_no_key" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_all_users" {
  command = plan

  variables {
    iam_users = ["*"]
  }

  expect_failures = [var.iam_users]
}

run "refuses_users_without_login" {
  command = plan

  variables {
    iam_login = false
    iam_users = ["app"]
  }

  expect_failures = [var.iam_users]
}

run "refuses_parameter_name" {
  command = plan

  variables {
    parameters = { "Max" = "1" }
  }

  expect_failures = [var.parameters]
}

run "refuses_no_tls" {
  command = plan

  variables {
    parameters = { "rds.force_ssl" = "0" }
  }

  expect_failures = [var.parameters]
}

run "refuses_no_tls_mysql" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    parameters     = { require_secure_transport = "0" }
  }

  expect_failures = [var.parameters]
}

run "refuses_replica_label" {
  command = plan

  variables {
    replicas = { "Reports" = {} }
  }

  expect_failures = [var.replicas]
}

run "refuses_long_replica_label" {
  command = plan

  variables {
    replicas = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = {} }
  }

  expect_failures = [var.replicas]
}

run "refuses_many_replicas" {
  command = plan

  variables {
    replicas = { r0 = {}, r1 = {}, r2 = {}, r3 = {}, r4 = {}, r5 = {}, r6 = {}, r7 = {}, r8 = {}, r9 = {}, r10 = {}, r11 = {}, r12 = {}, r13 = {}, r14 = {}, r15 = {} }
  }

  expect_failures = [var.replicas]
}

run "refuses_old_replica_class" {
  command = plan

  variables {
    replicas = { reports = { instance_class = "db.r4.large" } }
  }

  expect_failures = [var.replicas]
}

run "refuses_replica_zone_multi_az" {
  command = plan

  variables {
    replicas = { reports = { multi_az = true, availability_zone = "us-east-1a" } }
  }

  expect_failures = [var.replicas]
}

run "refuses_replicas_without_backups" {
  command = plan

  variables {
    backup_retention_days = 0
    replicas              = { reports = {} }
  }

  expect_failures = [var.replicas]
}

run "refuses_long_backups" {
  command = plan

  variables {
    backup_retention_days = 36
  }

  expect_failures = [var.backup_retention_days]
}

run "refuses_backup_window_words" {
  command = plan

  variables {
    backup_window = "night"
  }

  expect_failures = [var.backup_window]
}

run "refuses_short_backup_window" {
  command = plan

  variables {
    backup_window = "02:00-02:29"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_short_maintenance_window" {
  command = plan

  variables {
    maintenance_window = "sun:02:00-sun:02:29"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_windows_overlap" {
  command = plan

  variables {
    backup_window      = "02:00-03:00"
    maintenance_window = "sun:02:59-sun:04:00"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_windows_overlap_over_the_week" {
  command = plan

  variables {
    backup_window      = "23:30-00:30"
    maintenance_window = "sun:23:59-mon:01:00"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_maintenance_window_words" {
  command = plan

  variables {
    maintenance_window = "Sun:03:00-Sun:04:00"
  }

  expect_failures = [var.maintenance_window]
}

run "refuses_backup_copy_region" {
  command = plan

  variables {
    backup_copy = { region = "west", kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [var.backup_copy]
}

run "refuses_backup_copy_key" {
  command = plan

  variables {
    backup_copy = { region = "us-west-2", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [var.backup_copy]
}

run "refuses_backup_copy_days" {
  command = plan

  variables {
    backup_copy = { region = "us-west-2", kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111", retention_days = 36 }
  }

  expect_failures = [var.backup_copy]
}

run "refuses_backup_copy_without_backups" {
  command = plan

  variables {
    backup_retention_days = 0
    backup_copy           = { region = "us-west-2", kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [var.backup_copy]
}

run "refuses_backup_copy_same_region" {
  command = plan

  variables {
    backup_copy = { region = "us-east-1", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  expect_failures = [aws_db_instance_automated_backups_replication.this]
}

run "refuses_major_in_window" {
  command = plan

  variables {
    updates = { allow_major = true }
  }

  expect_failures = [var.updates]
}

run "refuses_ca" {
  command = plan

  variables {
    ca_certificate = "rds-ca-2019"
  }

  expect_failures = [var.ca_certificate]
}

run "refuses_role_feature" {
  command = plan

  variables {
    associated_roles = { s3import = "arn:aws:iam::111122223333:role/a" }
  }

  expect_failures = [var.associated_roles]
}

run "refuses_role_with_mysql" {
  command = plan

  variables {
    engine           = "mysql"
    engine_version   = "8.4"
    associated_roles = { s3Import = "arn:aws:iam::111122223333:role/a" }
  }

  expect_failures = [var.associated_roles]
}

run "refuses_role_name" {
  command = plan

  variables {
    associated_roles = { s3Import = "a" }
  }

  expect_failures = [var.associated_roles]
}

run "refuses_integration_label" {
  command = plan

  variables {
    engine_version = "17"
    integrations   = { "A" = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: a.b.c" } }
  }

  expect_failures = [var.integrations]
}

run "refuses_integration_target" {
  command = plan

  variables {
    engine_version = "17"
    integrations   = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:cluster:a", data_filter = "include: a.b.c" } }
  }

  expect_failures = [var.integrations]
}

run "refuses_integration_filter" {
  command = plan

  variables {
    engine_version = "17"
    integrations   = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "orders" } }
  }

  expect_failures = [var.integrations]
}

run "refuses_integration_version" {
  command = plan

  variables {
    integrations = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: a.b.c" } }
  }

  expect_failures = [var.integrations]
}

run "refuses_integration_without_backups" {
  command = plan

  variables {
    backup_retention_days = 0
    engine_version        = "17"
    integrations          = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: a.b.c" } }
  }

  expect_failures = [var.integrations]
}

run "refuses_integration_postgres_without_filter" {
  command = plan

  variables {
    engine_version = "17"
    integrations   = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [var.integrations]
}

run "refuses_integration_postgres_to_lakehouse" {
  command = plan

  variables {
    engine_version = "17"
    integrations   = { a = { target_arn = "arn:aws:glue:us-east-1:111122223333:catalog/orders", data_filter = "include: orders.*.*" } }
  }

  expect_failures = [var.integrations]
}

run "refuses_integration_parameter" {
  command = plan

  variables {
    parameters     = { session_replication_role = "replica" }
    engine_version = "17"
    integrations   = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: orders.*.*" } }
  }

  expect_failures = [var.parameters]
}

run "refuses_integration_few_slots" {
  command = plan

  variables {
    parameters     = { max_replication_slots = "19" }
    engine_version = "17"
    integrations   = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: orders.*.*" } }
  }

  expect_failures = [var.parameters]
}

run "refuses_integration_parameter_mysql" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    parameters     = { binlog_format = "MIXED" }
    integrations   = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [var.parameters]
}

run "refuses_insights_word" {
  command = plan

  variables {
    insights = "paid"
  }

  expect_failures = [var.insights]
}

run "refuses_insights_small_mysql" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    instance_class = "db.t3.small"
    insights       = "advanced"
  }

  expect_failures = [var.insights]
}

run "refuses_monitoring_seconds" {
  command = plan

  variables {
    enhanced_monitoring = { interval_seconds = 2 }
  }

  expect_failures = [var.enhanced_monitoring]
}

run "refuses_monitoring_role" {
  command = plan

  variables {
    enhanced_monitoring = { interval_seconds = 60 }
    role                = { arn = "a" }
  }

  expect_failures = [var.role]
}

run "refuses_two_kinds_of_roles" {
  command = plan

  variables {
    enhanced_monitoring      = { interval_seconds = 60 }
    role                     = { arn = "arn:aws:iam::111122223333:role/a" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/a"
  }

  expect_failures = [var.role]
}

run "refuses_role_without_monitoring" {
  command = plan

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/a" }
  }

  expect_failures = [var.role]
}

run "refuses_policy_name" {
  command = plan

  variables {
    enhanced_monitoring = { interval_seconds = 60 }
    managed_policy_arns = ["a"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "refuses_boundary_name" {
  command = plan

  variables {
    enhanced_monitoring      = { interval_seconds = 60 }
    permissions_boundary_arn = "a"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "refuses_logs_type" {
  command = plan

  variables {
    logs = { types = ["slowquery"] }
  }

  expect_failures = [var.logs]
}

run "refuses_logs_no_type" {
  command = plan

  variables {
    logs = { types = [] }
  }

  expect_failures = [var.logs]
}

run "refuses_logs_days" {
  command = plan

  variables {
    logs = { retention_days = 2 }
  }

  expect_failures = [var.logs]
}

run "refuses_logs_audit_events" {
  command = plan

  variables {
    logs = { audit_events = ["TABLE"] }
  }

  expect_failures = [var.logs]
}

run "refuses_logs_audit_users" {
  command = plan

  variables {
    logs = { audit_excluded_users = ["a,b"] }
  }

  expect_failures = [var.logs]
}

run "refuses_iam_log_without_iam" {
  command = plan

  variables {
    iam_login = false
    logs      = { create = true, types = ["iam-db-auth-error"] }
  }

  expect_failures = [var.logs]
}

run "refuses_alarms_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "a" }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarms_threshold_key" {
  command = plan

  variables {
    alarms = { thresholds = { disk = 1 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarms_disabled_key" {
  command = plan

  variables {
    alarms = { disabled = ["reports_cpu"] }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarms_percent" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 101 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarms_replica_lag" {
  command = plan

  variables {
    alarms = { thresholds = { replica_lag = 1 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarms_credits" {
  command = plan

  variables {
    alarms = { thresholds = { surplus_credits = 1 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarms_log_storage" {
  command = plan

  variables {
    alarms = { thresholds = { log_storage = 1 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarms_transaction_ids_mysql" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    alarms         = { thresholds = { transaction_ids = 1 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_alert_label" {
  command = plan

  variables {
    alerts = { "Team" = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" } }
  }

  expect_failures = [var.alerts]
}

run "refuses_alert_topic" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts.fifo" } }
  }

  expect_failures = [var.alerts]
}

run "refuses_alert_event" {
  command = plan

  variables {
    alerts = { team = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", events = ["creation"] } }
  }

  expect_failures = [var.alerts]
}

run "refuses_key_state" {
  command = plan

  variables {
    port = 5432
  }

  override_data {
    target = data.aws_kms_key.this["database"]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Disabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this["database"]]
}

run "refuses_key_manager" {
  command = plan

  variables {
    port = 5432
  }

  override_data {
    target = data.aws_kms_key.this["database"]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this["database"]]
}

run "refuses_key_spec" {
  command = plan

  variables {
    port = 5432
  }

  override_data {
    target = data.aws_kms_key.this["database"]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this["database"]]
}

run "refuses_key_usage" {
  command = plan

  variables {
    port = 5432
  }

  override_data {
    target = data.aws_kms_key.this["database"]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "111122223333", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY" }
  }

  expect_failures = [data.aws_kms_key.this["database"]]
}

run "refuses_key_account" {
  command = plan

  variables {
    port = 5432
  }

  override_data {
    target = data.aws_kms_key.this["database"]
    values = { arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", aws_account_id = "444455556666", enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT" }
  }

  expect_failures = [data.aws_kms_key.this["database"]]
}

run "refuses_key_of_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this["database"]]
}

run "refuses_replica_in_other_region_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    master_user = null
    replica_of  = { arn = "arn:aws:rds:eu-central-1:111122223333:db:shop-prod-orders" }
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_restored_key" {
  command   = apply
  state_key = "refuses_restored_key"

  variables {
    restore = { source_instance = "old" }
  }

  override_resource {
    target = aws_db_instance.this
    values = { kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222", username = "dbadmin" }
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_restored_user" {
  command   = apply
  state_key = "refuses_restored_user"

  variables {
    restore = { source_instance = "old" }
  }

  override_resource {
    target = aws_db_instance.this
    values = { kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", username = "root1" }
  }

  expect_failures = [aws_db_instance.this]
}

run "mariadb" {
  command   = apply
  state_key = "mariadb"

  providers = { aws = aws.maria }

  variables {
    engine         = "mariadb"
    engine_version = "11.8"
  }

  assert {
    condition     = aws_db_instance.this.engine == "mariadb" && aws_db_instance.this.port == 3306 && aws_db_parameter_group.this.family == "mariadb11.8" && aws_db_parameter_group.this.name == "shop-prod-orders-mariadb-11-8" && { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { require_secure_transport = ["1", "immediate"] } && aws_db_instance.this.iam_database_authentication_enabled && aws_db_instance.this.engine_lifecycle_support != "open-source-rds-extended-support-disabled"
    error_message = "MariaDB must have its port and family, force TLS and allow IAM login."
  }

  assert {
    condition     = length(aws_db_option_group.this[0].option) == 0 && aws_db_option_group.this[0].engine_name == "mariadb" && aws_db_option_group.this[0].major_engine_version == "11.8" && output.tls_port == 3306
    error_message = "MariaDB has an own empty option group."
  }
}

run "mariadb_with_everything" {
  command   = apply
  state_key = "mariadb_with_everything"

  providers = { aws = aws.maria }

  variables {
    engine         = "mariadb"
    engine_version = "11.8"
    storage        = { size_gb = 1000, iops = 40000 }
    iam_users      = ["app"]
    replicas       = { reports = {} }
    logs           = { create = true, types = ["audit", "error"], audit_events = ["CONNECT", "TABLE"] }
    instance_class = "db.r8g.large"
  }

  assert {
    condition     = aws_db_instance.this.storage_throughput == 625 && aws_db_instance.this.iops == 40000 && aws_db_instance.replica["reports"].option_group_name == aws_db_instance.this.option_group_name && output.connect_policy_json != null
    error_message = "MariaDB follows the rules of MySQL for disk, replicas and login."
  }

  assert {
    condition     = jsonencode({ for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }) == jsonencode({ MARIADB_AUDIT_PLUGIN = { version = "", port = 0, groups = [], settings = { SERVER_AUDIT_EVENTS = "CONNECT,TABLE", SERVER_AUDIT_EXCL_USERS = "rdsadmin" } } })
    error_message = "MariaDB must take the audit events, also TABLE."
  }
}

run "mariadb_10_11" {
  command = plan

  variables {
    engine         = "mariadb"
    engine_version = "10.11"
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "mariadb10.11"
    error_message = "Each long supported version must work."
  }
}

run "mariadb_11_4" {
  command = plan

  providers = { aws = aws.maria }

  variables {
    engine         = "mariadb"
    engine_version = "11.4"
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "mariadb11.4"
    error_message = "Each long supported version must work."
  }
}

run "mariadb_12_3" {
  command = plan

  variables {
    engine         = "mariadb"
    engine_version = "12.3"
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "mariadb12.3"
    error_message = "Each long supported version must work."
  }
}

run "mariadb_small_without_insights" {
  command = plan

  providers = { aws = aws.maria }

  variables {
    engine         = "mariadb"
    engine_version = "11.8"
    instance_class = "db.t4g.micro"
  }

  assert {
    condition     = !aws_db_instance.this.performance_insights_enabled
    error_message = "AWS has no performance data for small MariaDB."
  }
}

run "oracle" {
  command   = apply
  state_key = "oracle"

  providers = { aws = aws.oracle }

  variables {
    multi_az       = true
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
  }

  assert {
    condition     = aws_db_instance.this.engine == "oracle-ee" && aws_db_instance.this.license_model == "bring-your-own-license" && aws_db_instance.this.port == 1521 && aws_db_instance.this.multi_az && aws_db_instance.this.storage_encrypted
    error_message = "Enterprise Edition has only one license model."
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "oracle-ee-19" && aws_db_parameter_group.this.name == "shop-prod-orders-oracle-ee-19" && length(aws_db_parameter_group.this.parameter) == 0
    error_message = "Oracle has its own family."
  }

  assert {
    condition     = aws_db_option_group.this[0].engine_name == "oracle-ee" && aws_db_option_group.this[0].major_engine_version == "19" && aws_db_option_group.this[0].name_prefix == "shop-prod-orders-oracle-ee-19-" && aws_db_option_group.this[0].skip_destroy && jsonencode({ for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }) == jsonencode({ NATIVE_NETWORK_ENCRYPTION = { version = "", port = 0, groups = [], settings = { "SQLNET.CRYPTO_CHECKSUM_SERVER" = "REQUIRED", "SQLNET.CRYPTO_CHECKSUM_TYPES_SERVER" = "SHA256,SHA384,SHA512", "SQLNET.ENCRYPTION_SERVER" = "REQUIRED", "SQLNET.ENCRYPTION_TYPES_SERVER" = "AES256,AES192" } } })
    error_message = "Oracle must refuse connections without encryption."
  }

  assert {
    condition     = output.tls_port == null && output.connect_policy_json == null && length(output.tenant_database_ids) == 0 && local.iam_login == null
    error_message = "Oracle has no IAM login and no TLS port without the option SSL."
  }
}

run "oracle_se2" {
  command   = apply
  state_key = "oracle_se2"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-se2"
    engine_version = "19"
    instance_class = "db.t3.medium"
    license_model  = "license-included"
    database_name  = "SHOP"
    oracle         = { character_set = "WE8ISO8859P15", national_character_set = "UTF8" }
    storage        = { size_gb = 200 }
  }

  assert {
    condition     = aws_db_instance.this.license_model == "license-included" && aws_db_instance.this.db_name == "SHOP" && aws_db_instance.this.character_set_name == "WE8ISO8859P15" && aws_db_instance.this.nchar_character_set_name == "UTF8" && aws_db_instance.this.iops == 12000 && aws_db_instance.this.storage_throughput == 500
    error_message = "Standard Edition takes license, SID and character sets, and has free IOPS from 200 GB."
  }
}

run "oracle_se2_own_license" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-se2-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    license_model  = "bring-your-own-license"
  }

  assert {
    condition     = aws_db_instance.this.license_model == "bring-your-own-license" && aws_db_parameter_group.this.family == "oracle-se2-cdb-19"
    error_message = "Your own license must work."
  }
}

run "oracle_small_disk" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    storage        = { size_gb = 199 }
  }

  assert {
    condition     = local.iops == null && local.throughput == null
    error_message = "Below 200 GB there are no own IOPS."
  }
}

run "oracle_fast_disk" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    storage        = { size_gb = 200, iops = 40000 }
  }

  assert {
    condition     = aws_db_instance.this.iops == 40000 && aws_db_instance.this.storage_throughput == 500
    error_message = "Oracle keeps 500 MiB/s above 32000 IOPS."
  }
}

run "oracle_io2" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    storage        = { size_gb = 199, type = "io2", iops = 199000 }
  }

  assert {
    condition     = aws_db_instance.this.iops == 199000
    error_message = "io2 below 200 GB goes to 199000."
  }
}

run "oracle_full_version" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19.0.0.0.ru-2026-07.rur-2026-07.r1"
    instance_class = "db.r5b.4xlarge.tpc2.mem2x"
    updates        = { auto_minor = false }
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "oracle-ee-19" && aws_db_instance.this.instance_class == "db.r5b.4xlarge.tpc2.mem2x"
    error_message = "A full version and a class with more memory must work."
  }
}

run "oracle_options" {
  command   = apply
  state_key = "oracle_options"

  providers = { aws = aws.oracle }

  variables {
    engine           = "oracle-ee"
    engine_version   = "19"
    instance_class   = "db.r7i.xlarge"
    associated_roles = { S3_INTEGRATION = "arn:aws:iam::111122223333:role/shop-prod-orders-files" }
    options = {
      S3_INTEGRATION            = {}
      JVM                       = {}
      Timezone                  = { settings = { TIME_ZONE = "Europe/Berlin" } }
      NATIVE_NETWORK_ENCRYPTION = { settings = { "SQLNET.ALLOW_WEAK_CRYPTO" = "FALSE", "SQLNET.ENCRYPTION_SERVER" = "REQUESTED" } }
    }
  }

  assert {
    condition     = jsonencode({ for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["S3_INTEGRATION"]) == jsonencode({ version = "1.0", port = 0, groups = [], settings = {} }) && length(aws_db_option_group.this[0].option) == 4 && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["Timezone"].settings["TIME_ZONE"] == "Europe/Berlin"
    error_message = "Options must reach the group, S3 with the version that AWS needs."
  }

  assert {
    condition     = { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["NATIVE_NETWORK_ENCRYPTION"].settings["SQLNET.ENCRYPTION_SERVER"] == "REQUESTED" && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["NATIVE_NETWORK_ENCRYPTION"].settings["SQLNET.ALLOW_WEAK_CRYPTO"] == "FALSE" && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["NATIVE_NETWORK_ENCRYPTION"].settings["SQLNET.CRYPTO_CHECKSUM_SERVER"] == "REQUIRED"
    error_message = "Your settings win, the others stay."
  }

  assert {
    condition     = aws_db_instance_role_association.this["S3_INTEGRATION"].role_arn == "arn:aws:iam::111122223333:role/shop-prod-orders-files"
    error_message = "The role must be attached."
  }
}

run "oracle_ssl" {
  command   = apply
  state_key = "oracle_ssl"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    options        = { SSL = { settings = { "SQLNET.CIPHER_SUITE" = "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384" } } }
  }

  assert {
    condition     = jsonencode({ for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }) == jsonencode({ SSL = { version = "", port = 2484, groups = ["sg-0a1b2c3d4e5f60001"], settings = { "SQLNET.CIPHER_SUITE" = "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384", "SQLNET.SSL_VERSION" = "1.2" } } }) && output.tls_port == 2484
    error_message = "SSL replaces the native encryption and has a port of its own with your security groups."
  }
}

run "oracle_ssl_port" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    options        = { SSL = { port = 2500, version = null, settings = null } }
  }

  assert {
    condition     = output.tls_port == 2500
    error_message = "The port of SSL can be another one."
  }
}

run "oracle_oem" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    options        = { OEM = {} }
  }

  assert {
    condition     = { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["OEM"].port == 5500 && length(aws_db_option_group.this[0].option) == 2
    error_message = "OEM has its own port, and the encryption stays."
  }
}

run "oracle_tenants" {
  command   = apply
  state_key = "tenants"

  providers = { aws = aws.oracle26 }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "26"
    instance_class = "db.r7i.xlarge"
    database_name  = "SHOP"
    oracle = {
      multi_tenant = true
      tenant_databases = {
        sales = { name = "SALES", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } }
        hr    = { name = "HR", character_set = "WE8MSWIN1252", national_character_set = "UTF8", master_user = { name = "hradmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", secret_version_id = "11111111-1111-4111-8111-111111111111", password_version = 3 } }
      }
    }
    replicas = { standby = { replica_mode = "mounted" } }
  }

  assert {
    condition     = aws_db_instance.this.multi_tenant && aws_db_instance.this.db_name == "SHOP" && aws_db_parameter_group.this.family == "oracle-ee-cdb-26" && aws_db_option_group.this[0].major_engine_version == "26"
    error_message = "A CDB of version 26 must take more than one tenant."
  }

  assert {
    condition     = aws_rds_tenant_database.this["sales"].tenant_db_name == "SALES" && aws_rds_tenant_database.this["sales"].master_username == "salesadmin" && aws_rds_tenant_database.this["sales"].master_user_password_wo_version == 1 && aws_rds_tenant_database.this["sales"].master_user_password == null && aws_rds_tenant_database.this["sales"].final_snapshot_identifier == "shop-prod-orders-sales-final" && !aws_rds_tenant_database.this["sales"].skip_final_snapshot && aws_rds_tenant_database.this["sales"].db_instance_identifier == "shop-prod-orders"
    error_message = "A tenant database must get its user, a password outside of the state and a last snapshot."
  }

  assert {
    condition     = aws_rds_tenant_database.this["hr"].character_set_name == "WE8MSWIN1252" && aws_rds_tenant_database.this["hr"].nchar_character_set_name == "UTF8" && aws_rds_tenant_database.this["hr"].master_user_password_wo_version == 3 && aws_rds_tenant_database.this["hr"].tags["Name"] == "shop-prod-orders-hr"
    error_message = "A tenant database can have its own character sets."
  }

  assert {
    condition     = aws_db_instance.replica["standby"].replica_mode == "mounted" && toset(keys(output.tenant_database_ids)) == toset(["hr", "sales"])
    error_message = "A standby must be possible, and the IDs come out."
  }
}

run "oracle_tenants_without_snapshots" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    final_snapshot = false
    oracle         = { multi_tenant = true, tenant_databases = { sales = { name = "SALES", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } } }
  }

  assert {
    condition     = aws_rds_tenant_database.this["sales"].skip_final_snapshot && aws_rds_tenant_database.this["sales"].final_snapshot_identifier == null
    error_message = "final_snapshot counts for tenant databases too."
  }
}

run "oracle_replicas" {
  command   = apply
  state_key = "oracle_replicas"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    replicas       = { reports = { replica_mode = "open-read-only" }, standby = { replica_mode = "mounted", multi_az = true } }
    alarms         = { create = true }
  }

  assert {
    condition     = aws_db_instance.replica["reports"].replica_mode == "open-read-only" && aws_db_instance.replica["standby"].replica_mode == "mounted" && contains(keys(output.alarm_arns), "standby_replica_lag") && !contains(keys(output.alarm_arns), "transaction_ids")
    error_message = "Replicas must have their mode and an alarm for the delay."
  }
}

run "oracle_replica_of" {
  command   = apply
  state_key = "oracle_replica_of"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    master_user    = null
    replica_of     = { arn = "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders", replica_mode = "mounted" }
    storage        = { size_gb = 100 }
  }

  override_resource {
    target = aws_db_instance.this
    values = { engine = "oracle-ee", engine_version_actual = "19.0.0.0.ru-2026-07.rur-2026-07.r1", kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  assert {
    condition     = aws_db_instance.this.replica_mode == "mounted" && aws_db_instance.this.replicate_source_db == "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders" && length(aws_db_option_group.this) == 0
    error_message = "A replica in another Region has the option group that AWS makes for it."
  }
}

run "oracle_feed" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    integrations   = { analytics = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: ORCL.ORDERS.*" } }
  }

  assert {
    condition     = length(aws_db_parameter_group.this.parameter) == 0 && length(aws_rds_integration.this) == 1
    error_message = "Oracle 19 can send data to Redshift and needs no parameters."
  }
}

run "oracle_logs" {
  command   = apply
  state_key = "oracle_logs"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    logs           = { create = true, types = ["alert", "audit", "listener", "trace"] }
    parameters     = { open_cursors = "500", audit_trail = "db,extended" }
  }

  assert {
    condition     = aws_db_instance.this.enabled_cloudwatch_logs_exports == toset(["alert", "audit", "listener", "trace"]) && { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] }["open_cursors"] == ["500", "pending-reboot"]
    error_message = "All logs of Oracle must reach CloudWatch."
  }
}

run "directory_postgres" {
  command = plan

  variables {
    port   = 5432
    domain = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
  }

  assert {
    condition     = aws_db_instance.this.domain == "d-1234567890" && aws_db_instance.this.domain_iam_role_name == "shop-prod-ad"
    error_message = "The database must join the directory of AWS."
  }
}

run "directory_mysql" {
  command = plan

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
  }

  assert {
    condition     = aws_db_instance.this.domain == "d-1234567890" && aws_db_instance.this.domain_iam_role_name == "shop-prod-ad"
    error_message = "The database must join the directory of AWS."
  }
}

run "directory_oracle" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
  }

  assert {
    condition     = aws_db_instance.this.domain == "d-1234567890" && aws_db_instance.this.domain_iam_role_name == "shop-prod-ad"
    error_message = "The database must join the directory of AWS."
  }
}

run "directory_sql_server" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-ee"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    replicas       = { reports = {} }
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
  }

  assert {
    condition     = aws_db_instance.this.domain == "d-1234567890" && aws_db_instance.this.domain_iam_role_name == "shop-prod-ad" && aws_db_instance.replica["reports"].domain == "d-1234567890"
    error_message = "The database must join the directory of AWS."
  }
}

run "directory_db2" {
  command = plan

  providers = { aws = aws.db2 }

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
  }

  assert {
    condition     = aws_db_instance.this.domain == "d-1234567890" && aws_db_instance.this.domain_iam_role_name == "shop-prod-ad"
    error_message = "The database must join the directory of AWS."
  }
}

run "own_directory_oracle" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    domain         = { fqdn = "corp.example.com", ou = "OU=rds,DC=corp,DC=example,DC=com", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", dns_ips = ["10.0.0.10", "10.0.1.10"] }
  }

  assert {
    condition     = aws_db_instance.this.domain_fqdn == "corp.example.com" && aws_db_instance.this.domain_ou == "OU=rds,DC=corp,DC=example,DC=com" && aws_db_instance.this.domain_auth_secret_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" && aws_db_instance.this.domain_dns_ips == tolist(["10.0.0.10", "10.0.1.10"])
    error_message = "The database must join your own directory."
  }
}

run "own_directory_sql_server" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    domain         = { fqdn = "corp.example.com", ou = "OU=rds,DC=corp,DC=example,DC=com", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", dns_ips = ["10.0.0.10", "10.0.1.10"] }
  }

  assert {
    condition     = aws_db_instance.this.domain_fqdn == "corp.example.com" && aws_db_instance.this.domain_ou == "OU=rds,DC=corp,DC=example,DC=com" && aws_db_instance.this.domain_auth_secret_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" && aws_db_instance.this.domain_dns_ips == tolist(["10.0.0.10", "10.0.1.10"])
    error_message = "The database must join your own directory."
  }
}

run "own_directory_db2" {
  command = plan

  providers = { aws = aws.db2 }

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    domain         = { fqdn = "corp.example.com", ou = "OU=rds,DC=corp,DC=example,DC=com", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", dns_ips = ["10.0.0.10", "10.0.1.10"] }
  }

  assert {
    condition     = aws_db_instance.this.domain_fqdn == "corp.example.com" && aws_db_instance.this.domain_ou == "OU=rds,DC=corp,DC=example,DC=com" && aws_db_instance.this.domain_auth_secret_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" && aws_db_instance.this.domain_dns_ips == tolist(["10.0.0.10", "10.0.1.10"])
    error_message = "The database must join your own directory."
  }
}

run "oracle_running" {
  command   = apply
  state_key = "oraclerunning"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { character_set = "US7ASCII" }
    database_name  = "shop"
  }

  assert {
    condition     = aws_db_instance.this.character_set_name == "US7ASCII"
    error_message = "The database for the next runs."
  }
}

run "oracle_container" {
  command   = apply
  state_key = "oraclecontainer"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
  }

  override_resource {
    target = aws_db_instance.this
    values = { character_set_name = "AL32UTF8", username = "dbadmin", engine_version_actual = "19.0.0.0.ru-2026-07.rur-2026-07.r1", kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  assert {
    condition     = aws_db_instance.this.character_set_name == "AL32UTF8"
    error_message = "The database for the next run."
  }
}

run "oracle_container_with_own_character_set" {
  command   = plan
  state_key = "oraclecontainer"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { character_set = "UTF8" }
  }

  assert {
    condition     = aws_db_instance.this.character_set_name == "AL32UTF8"
    error_message = "AWS may answer with the character set of the container, which must not stop the plan."
  }
}

run "refuses_oracle_other_character_set" {
  command   = plan
  state_key = "oraclerunning"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { character_set = "UTF8" }
    database_name  = "shop"
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_oracle_other_edition" {
  command   = plan
  state_key = "oraclerunning"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    database_name  = "shop"
  }

  expect_failures = [aws_db_instance.this]
}

run "oracle_case_of_names" {
  command   = plan
  state_key = "oraclerunning"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { character_set = "US7ASCII" }
    database_name  = "SHOP"
    master_user    = { name = "DBADMIN", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  }

  assert {
    condition     = aws_db_instance.this.engine == "oracle-ee-cdb"
    error_message = "Oracle writes names in capitals, so only the letters count."
  }
}

run "refuses_oracle_multi_tenant_goes_back" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
  }

  override_resource {
    target          = aws_db_instance.this
    values          = { multi_tenant = true, username = "dbadmin", engine_version_actual = "19.0.0.0.ru-2026-07.rur-2026-07.r1", kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
    override_during = plan
  }

  expect_failures = [aws_db_instance.this]
}

run "oracle_upgrade_with_replicas" {
  command   = apply
  state_key = "oracleold"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
  }

  assert {
    condition     = aws_db_instance.this.engine_version == "19"
    error_message = "The database for the next run."
  }
}

run "oracle_upgrade_with_replicas_in_one_step" {
  command   = plan
  state_key = "oracleold"

  providers = { aws = aws.oracle26 }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "26"
    instance_class = "db.r7i.xlarge"
    updates        = { allow_major = true, immediately = true }
    replicas       = { standby = { replica_mode = "mounted" } }
  }

  assert {
    condition     = aws_db_instance.this.engine_version == "26"
    error_message = "AWS upgrades the replicas of Oracle too."
  }
}

run "oracle_restore_with_lasting_options" {
  command   = apply
  state_key = "oracle_restore_with_lasting_options"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    restore        = { snapshot_id = "old" }
    options        = { TDE = {}, Timezone = { settings = { TIME_ZONE = "Europe/Berlin" } } }
    storage        = { size_gb = 100 }
  }

  assert {
    condition     = length(aws_db_option_group.this[0].option) == 3 && aws_db_instance.this.license_model == "bring-your-own-license"
    error_message = "A restore needs the options that can never be removed."
  }
}

run "sql_server" {
  command   = apply
  state_key = "sql_server"

  providers = { aws = aws.sql }

  variables {
    multi_az       = true
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
  }

  assert {
    condition     = aws_db_instance.this.engine == "sqlserver-se" && aws_db_instance.this.license_model == "license-included" && aws_db_instance.this.port == 1433 && aws_db_instance.this.multi_az && aws_db_instance.this.max_allocated_storage == 40 && local.iops == null
    error_message = "Standard Edition with the license of AWS."
  }

  assert {
    condition     = aws_db_parameter_group.this.family == "sqlserver-se-16.0" && aws_db_parameter_group.this.name == "shop-prod-orders-sqlserver-se-16-00" && { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { "rds.force_ssl" = ["1", "pending-reboot"] } && output.tls_port == 1433
    error_message = "SQL Server must force TLS, with a parameter that AWS calls static."
  }

  assert {
    condition     = aws_db_option_group.this[0].major_engine_version == "16.00" && length(aws_db_option_group.this[0].option) == 0 && local.iam_login == null
    error_message = "SQL Server has an own empty option group."
  }
}

run "sql_server_names_and_time" {
  command   = apply
  state_key = "sqlrunning"

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    sql_server     = { collation = "Latin1_General_CI_AS", time_zone = "W. Europe Standard Time", restart_parameters = ["fill factor (%)"] }
    parameters     = { "max server memory (mb)" = "8192", "fill factor (%)" = "90", "rds.fips" = "1", "1222" = "1" }
  }

  assert {
    condition     = aws_db_instance.this.character_set_name == "Latin1_General_CI_AS" && aws_db_instance.this.timezone == "W. Europe Standard Time"
    error_message = "Collation and time zone must reach the database."
  }

  assert {
    condition     = { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { "max server memory (mb)" = ["8192", "immediate"], "fill factor (%)" = ["90", "pending-reboot"], "rds.fips" = ["1", "pending-reboot"], "1222" = ["1", "immediate"], "rds.force_ssl" = ["1", "pending-reboot"] }
    error_message = "SQL Server needs the right kind for each parameter."
  }
}

run "refuses_sql_server_other_time_zone" {
  command   = plan
  state_key = "sqlrunning"

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    sql_server     = { collation = "Latin1_General_CI_AS", time_zone = "UTC" }
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_sql_server_other_collation" {
  command   = plan
  state_key = "sqlrunning"

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    sql_server     = { collation = "Polish_CI_AS" }
  }

  expect_failures = [aws_db_instance.this]
}

run "sql_server_options" {
  command   = apply
  state_key = "sql_server_options"

  providers = { aws = aws.sql15 }

  variables {
    engine           = "sqlserver-se"
    engine_version   = "15.00"
    instance_class   = "db.r7i.xlarge"
    license_model    = "license-included"
    multi_az         = false
    parameters       = { "in-doubt xact resolution" = "1" }
    associated_roles = { S3_INTEGRATION = "arn:aws:iam::111122223333:role/shop-prod-orders-files" }
    domain           = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
    options = {
      SQLSERVER_BACKUP_RESTORE = { settings = { IAM_ROLE_ARN = "arn:aws:iam::111122223333:role/shop-prod-orders-files" } }
      SQLSERVER_AUDIT          = { settings = { PUBLISH_TO_CLOUDWATCH = "true" } }
      TDE                      = {}
      MSDTC                    = { port = 5001, settings = { AUTHENTICATION = "MUTUAL" } }
      SSAS                     = {}
      SSRS                     = { settings = { MAX_MEMORY = "45" } }
    }
  }

  assert {
    condition     = length(aws_db_option_group.this[0].option) == 6 && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["SQLSERVER_BACKUP_RESTORE"].settings["IAM_ROLE_ARN"] == "arn:aws:iam::111122223333:role/shop-prod-orders-files" && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["TDE"].port == 0 && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["MSDTC"].port == 5001 && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["SSAS"].port == 2383 && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["SSRS"].port == 8443 && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["SSRS"].groups[0] == "sg-0a1b2c3d4e5f60001"
    error_message = "All options of SQL Server must reach the group, with their ports."
  }
}

run "sql_server_audit_to_s3" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    options        = { SQLSERVER_AUDIT = { settings = { IAM_ROLE_ARN = "arn:aws:iam::111122223333:role/shop-prod-orders-files", S3_BUCKET_ARN = "arn:aws:s3:::shop-prod-audit" } } }
  }

  assert {
    condition     = { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["SQLSERVER_AUDIT"].settings["S3_BUCKET_ARN"] == "arn:aws:s3:::shop-prod-audit"
    error_message = "The audit files can go to a bucket."
  }
}

run "sql_server_governor_2025" {
  command = plan

  providers = { aws = aws.sql17 }

  variables {
    engine         = "sqlserver-se"
    engine_version = "17.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    options        = { RESOURCE_GOVERNOR = {} }
  }

  assert {
    condition     = length(aws_db_option_group.this[0].option) == 1
    error_message = "Standard Edition has the resource governor from 2025."
  }
}

run "sql_server_dtc_without_login" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    parameters     = { "in-doubt xact resolution" = "2" }
    options        = { MSDTC = { settings = { AUTHENTICATION = "NONE" } } }
  }

  assert {
    condition     = { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["MSDTC"].port == 5000 && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["MSDTC"].settings["TRANSACTION_LOG_SIZE"] == "4" && { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] }["in-doubt xact resolution"] == ["2", "immediate"]
    error_message = "MSDTC without a directory needs the parameter."
  }
}

run "sql_server_replicas" {
  command   = apply
  state_key = "sql_server_replicas"

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-ee"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    replicas       = { reports = {} }
    options        = { TDE = {}, RESOURCE_GOVERNOR = {} }
    updates        = { immediately = true }
  }

  assert {
    condition     = aws_db_instance.replica["reports"].replicate_source_db == "shop-prod-orders" && !aws_db_instance.replica["reports"].multi_az && aws_db_instance.replica["reports"].replica_mode == aws_db_instance.replica["reports"].replica_mode
    error_message = "Enterprise Edition can have replicas."
  }
}

run "sql_server_replica_of" {
  command   = apply
  state_key = "sql_server_replica_of"

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-ee"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    multi_az       = false
    master_user    = null
    replica_of     = { arn = "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders" }
    storage        = { size_gb = 100 }
  }

  override_resource {
    target = aws_db_instance.this
    values = { engine = "sqlserver-ee", engine_version_actual = "16.00.4325.4.v1", kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  assert {
    condition     = aws_db_instance.this.replicate_source_db == "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders" && length(aws_db_option_group.this) == 0
    error_message = "A replica in another Region has the option group that AWS makes for it."
  }
}

run "sql_server_express" {
  command   = apply
  state_key = "sql_server_express"

  providers = { aws = aws.sql15 }

  variables {
    engine         = "sqlserver-ex"
    engine_version = "15.00"
    instance_class = "db.t3.small"
    multi_az       = false
  }

  assert {
    condition     = aws_db_instance.this.license_model == "license-included" && !aws_db_instance.this.multi_az && aws_db_parameter_group.this.family == "sqlserver-ex-15.0"
    error_message = "Express has only the license of AWS and one zone."
  }
}

run "sql_server_web" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    multi_az       = true
    engine         = "sqlserver-web"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
  }

  assert {
    condition     = aws_db_instance.this.license_model == "license-included" && aws_db_instance.this.multi_az
    error_message = "Web 2022 can have two zones."
  }
}

run "sql_server_own_media" {
  command   = apply
  state_key = "sql_server_own_media"

  providers = { aws = aws.sql17 }

  variables {
    engine         = "sqlserver-ee"
    engine_version = "17.00.4075.5.v1"
    instance_class = "db.r7i.xlarge"
    license_model  = "bring-your-own-media"
    updates        = { auto_minor = false }
  }

  assert {
    condition     = aws_db_instance.this.license_model == "bring-your-own-media" && aws_db_instance.this.engine_version == "17.00.4075.5.v1" && aws_db_parameter_group.this.family == "sqlserver-ee-17.0"
    error_message = "Your own media must work with your engine version."
  }
}

run "sql_server_developer" {
  command = plan

  providers = { aws = aws.sql17 }

  variables {
    engine         = "sqlserver-dev-ee"
    engine_version = "17.00.4075.5.my-dev-cev"
    instance_class = "db.r7i.xlarge"
    updates        = { auto_minor = false }
  }

  assert {
    condition     = aws_db_instance.this.license_model == "bring-your-own-license" && aws_db_parameter_group.this.family == "sqlserver-dev-ee-17.0" && aws_db_option_group.this[0].engine_name == "sqlserver-dev-ee"
    error_message = "Developer Edition must work with your engine version."
  }
}

run "sql_server_developer_standard" {
  command = plan

  providers = { aws = aws.sql17 }

  variables {
    engine         = "sqlserver-dev-se"
    engine_version = "17.00.4075.5.my-dev-cev"
    instance_class = "db.r7i.xlarge"
    multi_az       = false
    updates        = { auto_minor = false }
  }

  assert {
    condition     = aws_db_instance.this.engine == "sqlserver-dev-se"
    error_message = "The small Developer Edition must work."
  }
}

run "sql_server_disk_fast" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 1000, iops = 80000, throughput = 2000 }
  }

  assert {
    condition     = aws_db_instance.this.iops == 80000 && aws_db_instance.this.storage_throughput == 2000
    error_message = "SQL Server has its own limits for disks."
  }
}

run "sql_server_disk_small_fast" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 20, iops = 10000, throughput = 125 }
  }

  assert {
    condition     = aws_db_instance.this.iops == 10000 && aws_db_instance.this.storage_throughput == 125
    error_message = "SQL Server has its own limits for disks."
  }
}

run "sql_server_disk_large" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 16384, max_size_gb = 0, iops = 8192 }
  }

  assert {
    condition     = aws_db_instance.this.allocated_storage == 16384 && aws_db_instance.this.iops == 8192
    error_message = "SQL Server has its own limits for disks."
  }
}

run "sql_server_disk_grows" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 3000 }
  }

  assert {
    condition     = aws_db_instance.this.max_allocated_storage == 6000 && local.iops == null
    error_message = "SQL Server has its own limits for disks."
  }
}

run "sql_server_disk_nearly_largest" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 10000, iops = 8192 }
  }

  assert {
    condition     = aws_db_instance.this.max_allocated_storage == 16384
    error_message = "SQL Server has its own limits for disks."
  }
}

run "sql_server_disk_io2" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 20000, type = "io2", iops = 20000 }
  }

  assert {
    condition     = aws_db_instance.this.max_allocated_storage == 40000
    error_message = "SQL Server has its own limits for disks."
  }
}

run "sql_server_disk_io1" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 1280, max_size_gb = 0, type = "io1", iops = 64000 }
  }

  assert {
    condition     = aws_db_instance.this.iops == 64000
    error_message = "SQL Server has its own limits for disks."
  }
}

run "sql_server_logs_one_zone" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-ee"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    multi_az       = false
    replicas       = { reports = {} }
    logs           = { create = true }
  }

  assert {
    condition     = toset(keys(module.log_group)) == toset(["shop-prod-orders.node1/error", "shop-prod-orders.node2/error", "shop-prod-orders-reports.node1/error"])
    error_message = "The group of the second node must stay while multi_az waits for the window."
  }
}

run "sql_server_express_logs" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-ex"
    engine_version = "16.00"
    instance_class = "db.t3.small"
    multi_az       = false
    logs           = { create = true }
  }

  assert {
    condition     = keys(module.log_group) == ["shop-prod-orders.node1/error"]
    error_message = "Express never has a second node."
  }
}

run "sql_server_logs" {
  command   = apply
  state_key = "sql_server_logs"

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    logs           = { create = true, types = ["error", "agent"] }
  }

  assert {
    condition     = aws_db_instance.this.enabled_cloudwatch_logs_exports == toset(["agent", "error"]) && toset(keys(module.log_group)) == toset(["shop-prod-orders.node1/agent", "shop-prod-orders.node1/error", "shop-prod-orders.node2/agent", "shop-prod-orders.node2/error"])
    error_message = "Both logs of SQL Server must reach CloudWatch."
  }
}

run "db2" {
  command   = apply
  state_key = "db2"

  providers = { aws = aws.db2 }

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    database_name  = "shop"
    logs           = { create = true }
  }

  assert {
    condition     = aws_db_instance.this.engine == "db2-ae" && aws_db_instance.this.license_model == "bring-your-own-license" && aws_db_instance.this.port == 50000 && aws_db_instance.this.db_name == "shop" && aws_db_parameter_group.this.family == "db2-ae-12.1" && aws_db_parameter_group.this.name == "shop-prod-orders-db2-ae-12-1"
    error_message = "Db2 must have its port, name and family."
  }

  assert {
    condition     = { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { db2comm = ["SSL", "pending-reboot"], ssl_svcename = ["50443", "pending-reboot"], "rds.ibm_customer_id" = ["1234567", "immediate"], "rds.ibm_site_id" = ["1234567890", "immediate"] } && output.tls_port == 50443 && output.port == 50000
    error_message = "Db2 must listen only with TLS, and know the numbers of IBM."
  }

  assert {
    condition     = aws_db_instance.this.enabled_cloudwatch_logs_exports == toset(["diag.log"]) && length(module.log_group) == 1 && length(aws_db_option_group.this[0].option) == 0
    error_message = "The log of Db2 must reach CloudWatch."
  }
}

run "db2_logs" {
  command   = apply
  state_key = "db2_logs"

  providers = { aws = aws.db2 }

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    insights       = "advanced"
    logs           = { create = true, types = ["diag.log", "notify.log", "slowquery"] }
  }

  assert {
    condition     = toset(keys(module.log_group)) == toset(["shop-prod-orders/diagnostic", "shop-prod-orders/notify", "shop-prod-orders/slowquery"]) && aws_db_instance.this.enabled_cloudwatch_logs_exports == toset(["diag.log", "notify.log", "slowquery"])
    error_message = "AWS uses other names for the log groups of Db2."
  }
}

run "db2_marketplace" {
  command   = apply
  state_key = "db2_marketplace"

  providers = { aws = aws.db2 }

  variables {
    engine         = "db2-se"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "marketplace-license"
    db2            = { tls_port = 50001, time_zone = "Europe/Berlin" }
  }

  assert {
    condition     = aws_db_instance.this.license_model == "marketplace-license" && aws_db_instance.this.timezone == "Europe/Berlin" && { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] } == { db2comm = ["SSL", "pending-reboot"], ssl_svcename = ["50001", "pending-reboot"] }
    error_message = "A license of the Marketplace needs no numbers."
  }
}

run "db2_marketplace_defaults" {
  command = plan

  providers = { aws = aws.db2 }

  variables {
    engine         = "db2-se"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "marketplace-license"
  }

  assert {
    condition     = output.tls_port == 50443
    error_message = "The input db2 is not needed then."
  }
}

run "db2_community" {
  command = plan

  providers = { aws = aws.db2 }

  variables {
    engine           = "db2-ce"
    engine_version   = "12.1"
    instance_class   = "db.t3.medium"
    db2              = { customer_id = "1234567", site_id = "1234567890" }
    options          = { DB2_AUDIT = { settings = { IAM_ROLE_ARN = "arn:aws:iam::111122223333:role/shop-prod-orders-files", S3_BUCKET_ARN = "arn:aws:s3:::shop-prod-audit" } } }
    associated_roles = { S3_INTEGRATION = "arn:aws:iam::111122223333:role/shop-prod-orders-files" }
  }

  assert {
    condition     = aws_db_instance.this.license_model == "bring-your-own-license" && { for option in aws_db_option_group.this[0].option : option.option_name => { version = try(coalesce(option.version), ""), port = coalesce(option.port, 0), groups = try([for group in option.vpc_security_group_memberships : group], []), settings = { for setting in option.option_settings : setting.name => setting.value } } }["DB2_AUDIT"].settings["IAM_ROLE_ARN"] == "arn:aws:iam::111122223333:role/shop-prod-orders-files"
    error_message = "The free edition can send its audit files to S3."
  }
}

run "db2_replica_of" {
  command   = apply
  state_key = "db2_replica_of"

  providers = { aws = aws.db2 }

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    master_user    = null
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    replica_of     = { arn = "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders", replica_mode = "open-read-only" }
    storage        = { size_gb = 100 }
    alarms         = { create = true }
  }

  override_resource {
    target = aws_db_instance.this
    values = { engine = "db2-ae", engine_version_actual = "12.1.4.0.sb00080714.r1", kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  assert {
    condition     = aws_db_instance.this.replica_mode == "open-read-only" && { for parameter in aws_db_parameter_group.this.parameter : parameter.name => [parameter.value, parameter.apply_method] }["rds.ibm_site_id"] == ["1234567890", "immediate"] && !contains(keys(output.alarm_arns), "replica_lag")
    error_message = "A Db2 replica in another Region needs the parameter group with the numbers."
  }
}

run "refuses_version_old_mariadb" {
  command = plan

  variables {
    engine         = "mariadb"
    engine_version = "10.6"
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_mariadb_short" {
  command = plan

  variables {
    engine         = "mariadb"
    engine_version = "11"
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_mariadb_between" {
  command = plan

  variables {
    engine         = "mariadb"
    engine_version = "12.2"
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_oracle_21" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "21"
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_oracle_26_non_cdb" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "26"
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_oracle_26_se2" {
  command = plan

  variables {
    engine         = "oracle-se2-cdb"
    engine_version = "26"
    license_model  = "bring-your-own-license"
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_oracle_form" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19.0.0.0"
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_sql_2017" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "14.00"
    license_model  = "license-included"
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_sql_form" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "2022"
    license_model  = "license-included"
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_sql_web_2025" {
  command = plan

  variables {
    engine         = "sqlserver-web"
    engine_version = "17.00"
    multi_az       = false
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_sql_dev_se_2022" {
  command = plan

  variables {
    engine         = "sqlserver-dev-se"
    engine_version = "16.00.4325.4.x"
    multi_az       = false
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_db2_11" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "11.5"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_version_db2_form" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    updates        = { auto_minor = false }
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.engine_version]
}

run "refuses_license_with_postgres" {
  command = plan

  variables {
    license_model = "bring-your-own-license"
  }

  expect_failures = [var.license_model]
}

run "refuses_license_missing_oracle" {
  command = plan

  variables {
    engine         = "oracle-se2"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.license_model]
}

run "refuses_license_missing_sql_server" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.license_model]
}

run "refuses_license_included_enterprise" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
  }

  expect_failures = [var.license_model]
}

run "refuses_license_missing_db2" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.xlarge"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
  }

  expect_failures = [var.license_model]
}

run "refuses_license_with_replica_of" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    master_user    = null
    license_model  = "bring-your-own-license"
    replica_of     = { arn = "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders", replica_mode = "mounted" }
  }

  expect_failures = [var.license_model]
}

run "refuses_own_media_without_version" {
  command = plan

  variables {
    engine         = "sqlserver-ee"
    engine_version = "17.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "bring-your-own-media"
  }

  expect_failures = [var.license_model]
}

run "refuses_developer_without_version" {
  command = plan

  variables {
    engine         = "sqlserver-dev-ee"
    engine_version = "17.00"
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.license_model]
}

run "refuses_graviton_with_oracle" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r8g.large"
  }

  expect_failures = [var.instance_class]
}

run "refuses_graviton_with_db2" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.m8gd.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
  }

  expect_failures = [var.instance_class]
}

run "refuses_large_db2_community" {
  command = plan

  variables {
    engine         = "db2-ce"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
  }

  expect_failures = [var.instance_class]
}

run "refuses_long_sid" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    database_name  = "SHOPORDER"
  }

  expect_failures = [var.database_name]
}

run "refuses_reserved_sid" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    database_name  = "null"
  }

  expect_failures = [var.database_name]
}

run "refuses_database_name_sql_server" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    database_name  = "shop"
  }

  expect_failures = [var.database_name]
}

run "refuses_user_db2" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    master_user    = { name = "rdsdb", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  }

  expect_failures = [var.master_user]
}

run "refuses_restore_multi_tenant_with_user" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    restore        = { snapshot_id = "old" }
    oracle         = { multi_tenant = true }
  }

  expect_failures = [var.master_user]
}

run "restore_multi_tenant" {
  command   = apply
  state_key = "restore_multi_tenant"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    master_user    = null
    restore        = { snapshot_id = "old" }
    oracle         = { multi_tenant = true }
  }

  assert {
    condition     = aws_db_instance.this.multi_tenant && aws_db_instance.this.password_wo_version == null
    error_message = "A multi-tenant backup keeps its users."
  }
}

run "refuses_db2_slow_log_without_insights" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    logs           = { types = ["slowquery"] }
  }

  expect_failures = [var.logs]
}

run "refuses_user_sys" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    master_user    = { name = "SYS", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  }

  expect_failures = [var.master_user]
}

run "refuses_replica_of_standard_edition" {
  command = plan

  variables {
    engine         = "oracle-se2"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    master_user    = null
    replica_of     = { arn = "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders", replica_mode = "mounted" }
  }

  expect_failures = [var.replica_of]
}

run "refuses_replica_of_without_mode" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    master_user    = null
    replica_of     = { arn = "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders" }
  }

  expect_failures = [var.replica_of]
}

run "refuses_replica_of_mode_postgres" {
  command = plan

  variables {
    master_user = null
    replica_of  = { arn = "arn:aws:rds:eu-central-1:111122223333:db:shop-prod-orders", replica_mode = "mounted" }
  }

  expect_failures = [var.replica_of]
}

run "refuses_db2_replica_in_same_region" {
  command = plan

  providers = { aws = aws.db2 }

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    master_user    = null
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    replica_of     = { arn = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-old", replica_mode = "mounted" }
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_sql_server_port" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    port           = 3389
  }

  expect_failures = [var.port]
}

run "refuses_multi_az_express" {
  command = plan

  variables {
    multi_az       = true
    engine         = "sqlserver-ex"
    engine_version = "16.00"
    instance_class = "db.t3.small"
  }

  expect_failures = [var.multi_az]
}

run "refuses_multi_az_web_2019" {
  command = plan

  variables {
    multi_az       = true
    engine         = "sqlserver-web"
    engine_version = "15.00"
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.multi_az]
}

run "refuses_multi_az_without_backups" {
  command = plan

  variables {
    multi_az              = true
    engine                = "sqlserver-se"
    engine_version        = "16.00"
    instance_class        = "db.r7i.xlarge"
    license_model         = "license-included"
    backup_retention_days = 0
  }

  expect_failures = [var.multi_az]
}

run "refuses_multi_az_sql_replica" {
  command = plan

  variables {
    multi_az       = true
    engine         = "sqlserver-ee"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    master_user    = null
    replica_of     = { arn = "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders" }
  }

  expect_failures = [var.multi_az]
}

run "refuses_storage_sql_too_large" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 16385, iops = 10000 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_sql_few_iops" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 20, iops = 2999 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_sql_many_iops" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 20, iops = 10001 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_sql_low_throughput" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { throughput = 124 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_sql_high_throughput" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { throughput = 751 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_sql_iops_for_growth" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 3001 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_sql_io1_ratio" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 2000, type = "io1", iops = 2000 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_sql_io1_most" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 2000, type = "io1", iops = 64001 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_sql_max" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    storage        = { size_gb = 20, max_size_gb = 16385, iops = 9000 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_oracle_iops_small" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    storage        = { size_gb = 199, iops = 12000 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_oracle_io1" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    storage        = { size_gb = 199, type = "io1", iops = 9951 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_oracle_io2" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    storage        = { size_gb = 199, type = "io2", iops = 199001 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_log_volume_oracle" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    storage        = { size_gb = 1000, type = "io2", iops = 5000, dedicated_log_volume = true }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_db2_iops_small" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    storage        = { size_gb = 399, iops = 12000 }
  }

  expect_failures = [var.storage]
}

run "refuses_storage_maria_throughput" {
  command = plan

  variables {
    engine         = "mariadb"
    engine_version = "11.8"
    storage        = { size_gb = 1000, iops = 40000, throughput = 624 }
  }

  expect_failures = [var.storage]
}

run "refuses_iam_users_oracle" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    iam_users      = ["app"]
  }

  expect_failures = [var.iam_users]
}

run "refuses_no_tls_sql_server" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    parameters     = { "rds.force_ssl" = "0" }
  }

  expect_failures = [var.parameters]
}

run "refuses_no_tls_db2" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    parameters     = { db2comm = "TCPIP" }
  }

  expect_failures = [var.parameters]
}

run "refuses_parameter_with_space" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    parameters     = { "open cursors" = "1" }
  }

  expect_failures = [var.parameters]
}

run "refuses_replicas_db2" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    replicas       = { reports = { replica_mode = "mounted" } }
  }

  expect_failures = [var.replicas]
}

run "refuses_replicas_standard_edition" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    replicas       = { reports = {} }
  }

  expect_failures = [var.replicas]
}

run "refuses_replicas_without_mode" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    replicas       = { reports = {} }
  }

  expect_failures = [var.replicas]
}

run "refuses_replicas_mode_postgres" {
  command = plan

  variables {
    replicas = { reports = { replica_mode = "mounted" } }
  }

  expect_failures = [var.replicas]
}

run "refuses_many_replicas_oracle" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    replicas       = { r0 = { replica_mode = "mounted" }, r1 = { replica_mode = "mounted" }, r2 = { replica_mode = "mounted" }, r3 = { replica_mode = "mounted" }, r4 = { replica_mode = "mounted" }, r5 = { replica_mode = "mounted" } }
  }

  expect_failures = [var.replicas]
}

run "refuses_sql_server_replica_multi_az" {
  command = plan

  variables {
    engine         = "sqlserver-ee"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    replicas       = { reports = { multi_az = true } }
  }

  expect_failures = [var.replicas]
}

run "refuses_sql_server_small_replica" {
  command = plan

  variables {
    engine         = "sqlserver-ee"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    replicas       = { reports = { instance_class = "db.r7i.large" } }
  }

  expect_failures = [var.replicas]
}

run "refuses_graviton_replica_oracle" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    replicas       = { reports = { replica_mode = "mounted", instance_class = "db.r8g.large" } }
  }

  expect_failures = [var.replicas]
}

run "refuses_minor_with_auto_sql_server" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00.4325.4.v1"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
  }

  expect_failures = [var.updates]
}

run "refuses_minor_with_auto_oracle" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19.0.0.0.ru-2026-07.rur-2026-07.r1"
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [var.updates]
}

run "refuses_role_feature_db2" {
  command = plan

  variables {
    engine           = "db2-ae"
    engine_version   = "12.1"
    instance_class   = "db.r7i.large"
    license_model    = "bring-your-own-license"
    db2              = { customer_id = "1234567", site_id = "1234567890" }
    associated_roles = { s3Import = "arn:aws:iam::111122223333:role/shop-prod-orders-files" }
  }

  expect_failures = [var.associated_roles]
}

run "refuses_oracle_role_without_option" {
  command = plan

  variables {
    engine           = "oracle-ee"
    engine_version   = "19"
    instance_class   = "db.r7i.xlarge"
    associated_roles = { S3_INTEGRATION = "arn:aws:iam::111122223333:role/shop-prod-orders-files" }
  }

  expect_failures = [var.associated_roles]
}

run "refuses_oracle_option_without_role" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    options        = { S3_INTEGRATION = {} }
  }

  expect_failures = [var.associated_roles]
}

run "refuses_integration_mariadb" {
  command = plan

  variables {
    engine         = "mariadb"
    engine_version = "11.8"
    integrations   = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: a.b" } }
  }

  expect_failures = [var.integrations]
}

run "refuses_integration_oracle_26" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "26"
    instance_class = "db.r7i.xlarge"
    integrations   = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111", data_filter = "include: a.b.c" } }
  }

  expect_failures = [var.integrations]
}

run "refuses_integration_oracle_without_filter" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    integrations   = { a = { target_arn = "arn:aws:redshift:us-east-1:111122223333:namespace:11111111-1111-4111-8111-111111111111" } }
  }

  expect_failures = [var.integrations]
}

run "refuses_insights_small_mariadb" {
  command = plan

  variables {
    engine         = "mariadb"
    engine_version = "11.8"
    instance_class = "db.t4g.small"
    insights       = "advanced"
  }

  expect_failures = [var.insights]
}

run "refuses_log_type_sql_server" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    logs           = { types = ["audit"] }
  }

  expect_failures = [var.logs]
}

run "refuses_log_type_oracle_agent" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    logs           = { types = ["oemagent"] }
  }

  expect_failures = [var.logs]
}

run "refuses_audit_table_mysql" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    logs           = { audit_events = ["TABLE"] }
  }

  expect_failures = [var.logs]
}

run "refuses_alarm_lag_db2" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    master_user    = null
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    replica_of     = { arn = "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders", replica_mode = "mounted" }
    alarms         = { thresholds = { replica_lag = 1 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_options_postgres" {
  command = plan

  variables {
    options = { SSL = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_mysql" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    options        = { MARIADB_AUDIT_PLUGIN = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_null" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    options        = { JVM = null }
  }

  expect_failures = [var.options]
}

run "refuses_options_oem_agent" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    options        = { OEM_AGENT = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_two_encryptions" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    options        = { SSL = {}, NATIVE_NETWORK_ENCRYPTION = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_oem_26" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "26"
    instance_class = "db.r7i.xlarge"
    options        = { OEM = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_tde_standard" {
  command = plan

  variables {
    engine         = "oracle-se2"
    engine_version = "19"
    instance_class = "db.t3.medium"
    license_model  = "license-included"
    options        = { TDE = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_ssis_2025" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "17.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
    options        = { SSIS = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_pbirs" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "17.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
    options        = { PBIRS = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_ssas_2022" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    multi_az       = false
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
    options        = { SSAS = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_governor_2022" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    options        = { RESOURCE_GOVERNOR = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_governor_developer_2019" {
  command = plan

  variables {
    engine         = "sqlserver-dev-ee"
    engine_version = "15.00.4435.7.x"
    instance_class = "db.r7i.xlarge"
    updates        = { auto_minor = false }
    options        = { RESOURCE_GOVERNOR = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_ssrs_without_memory" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
    options        = { SSRS = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_dtc_without_parameter" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    options        = { MSDTC = { settings = { AUTHENTICATION = "NONE" } } }
  }

  expect_failures = [var.options]
}

run "refuses_options_dtc_mutual_without_domain" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    parameters     = { "in-doubt xact resolution" = "1" }
    options        = { MSDTC = { settings = { AUTHENTICATION = "MUTUAL" } } }
  }

  expect_failures = [var.options]
}

run "refuses_options_ssrs_without_domain" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    options        = { SSRS = { settings = { MAX_MEMORY = "45" } } }
  }

  expect_failures = [var.options]
}

run "refuses_options_ssrs_with_replicas" {
  command = plan

  variables {
    engine         = "sqlserver-ee"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
    replicas       = { reports = {} }
    options        = { SSRS = { settings = { MAX_MEMORY = "45" } } }
  }

  expect_failures = [var.options]
}

run "refuses_options_ssas_multi_az" {
  command = plan

  variables {
    multi_az       = true
    engine         = "sqlserver-se"
    engine_version = "15.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
    options        = { SSAS = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_ssrs_own_media" {
  command = plan

  variables {
    engine         = "sqlserver-ee"
    engine_version = "16.00.4325.4.v1"
    instance_class = "db.r7i.xlarge"
    license_model  = "bring-your-own-media"
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
    updates        = { auto_minor = false }
    options        = { SSRS = { settings = { MAX_MEMORY = "45" } } }
  }

  expect_failures = [var.options]
}

run "refuses_options_port_without_need" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    options        = { JVM = { port = 5000 } }
  }

  expect_failures = [var.options]
}

run "refuses_options_port_of_database" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    port           = 2500
    options        = { SSL = { port = 2500 } }
  }

  expect_failures = [var.options]
}

run "refuses_options_port_ssas" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "15.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    multi_az       = false
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
    options        = { SSAS = { port = 2384 } }
  }

  expect_failures = [var.options]
}

run "refuses_options_port_taken" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    parameters     = { "in-doubt xact resolution" = "1" }
    options        = { MSDTC = { port = 3389, settings = { AUTHENTICATION = "NONE" } } }
  }

  expect_failures = [var.options]
}

run "refuses_options_missing_role" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    options        = { SQLSERVER_BACKUP_RESTORE = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_audit_without_place" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    options        = { SQLSERVER_AUDIT = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_password" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
    options        = { SSRS = { settings = { MAX_MEMORY = "45", SMTP_PASSWORD = "x" } } }
  }

  expect_failures = [var.options]
}

run "refuses_options_arn_form" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    options        = { SQLSERVER_BACKUP_RESTORE = { settings = { IAM_ROLE_ARN = "role" } } }
  }

  expect_failures = [var.options]
}

run "refuses_options_old_tls" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    options        = { SSL = { settings = { "SQLNET.SSL_VERSION" = "1.0" } } }
  }

  expect_failures = [var.options]
}

run "refuses_options_web_tde" {
  command = plan

  variables {
    engine         = "sqlserver-web"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    options        = { TDE = {} }
  }

  expect_failures = [var.options]
}

run "refuses_options_replica_of" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    master_user    = null
    replica_of     = { arn = "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders", replica_mode = "mounted" }
    options        = { JVM = {} }
  }

  expect_failures = [var.options]
}

run "refuses_domain_mix" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    domain         = { directory_id = "d-1234567890", fqdn = "corp.example.com" }
  }

  expect_failures = [var.domain]
}

run "refuses_domain_empty" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    domain         = {}
  }

  expect_failures = [var.domain]
}

run "refuses_domain_mariadb" {
  command = plan

  variables {
    engine         = "mariadb"
    engine_version = "11.8"
    domain         = { directory_id = "d-1234567890", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
  }

  expect_failures = [var.domain]
}

run "refuses_domain_own_postgres" {
  command = plan

  variables {
    domain = { fqdn = "corp.example.com", ou = "OU=rds,DC=corp,DC=example,DC=com", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", dns_ips = ["10.0.0.10", "10.0.1.10"] }
  }

  expect_failures = [var.domain]
}

run "refuses_domain_directory_form" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    domain         = { directory_id = "corp", role_arn = "arn:aws:iam::111122223333:role/directory/shop-prod-ad" }
  }

  expect_failures = [var.domain]
}

run "refuses_domain_role_form" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    domain         = { directory_id = "d-1234567890", role_arn = "shop" }
  }

  expect_failures = [var.domain]
}

run "refuses_domain_one_dns" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    domain         = { fqdn = "corp.example.com", ou = "OU=rds,DC=corp,DC=example,DC=com", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", dns_ips = ["10.0.0.10"] }
  }

  expect_failures = [var.domain]
}

run "refuses_domain_long_fqdn_sql_server" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    domain         = { fqdn = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.example.com", ou = "OU=rds,DC=corp,DC=example,DC=com", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", dns_ips = ["10.0.0.10", "10.0.1.10"] }
  }

  expect_failures = [var.domain]
}

run "refuses_domain_ou" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    domain         = { fqdn = "corp.example.com", ou = "rds", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", dns_ips = ["10.0.0.10", "10.0.1.10"] }
  }

  expect_failures = [var.domain]
}

run "refuses_domain_long_fqdn" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    domain         = { fqdn = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.example", ou = "OU=rds,DC=corp,DC=example,DC=com", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", dns_ips = ["10.0.0.10", "10.0.1.10"] }
  }

  expect_failures = [var.domain]
}

run "refuses_oracle_with_postgres" {
  command = plan

  variables {
    oracle = {}
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_character_set" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { character_set = "UTF-8" }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_national_set" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { national_character_set = "AL32UTF8" }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_sets_with_restore" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    restore        = { snapshot_id = "old" }
    oracle         = { character_set = "AL32UTF8" }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_multi_tenant_non_cdb" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_tenants_single" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { tenant_databases = { sales = { name = "SALES", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } } }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_tenant_label" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true, tenant_databases = { Sales = { name = "SALES", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } } }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_tenant_same_name" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true, tenant_databases = { a = { name = "SALES", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } }, b = { name = "sales", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } } }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_tenant_name_of_first" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true, tenant_databases = { a = { name = "orcl", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } } }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_tenant_long_name" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true, tenant_databases = { a = { name = "SALESDATA", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } } }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_tenant_user" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true, tenant_databases = { a = { name = "SALES", master_user = { name = "system", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } } }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_tenant_secret" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true, tenant_databases = { a = { name = "HR", master_user = { name = "a", secret_arn = "x" } } } }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_tenant_password_version" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true, tenant_databases = { a = { name = "SALES", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", password_version = 0 } } } }
  }

  expect_failures = [var.oracle]
}

run "refuses_oracle_tenant_set" {
  command = plan

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true, tenant_databases = { a = { name = "SALES", character_set = "X", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } } }
  }

  expect_failures = [var.oracle]
}

run "own_directory_one_dns" {
  command = plan

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    domain         = { fqdn = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.example.com", ou = "OU=rds,DC=corp,DC=example,DC=com", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", dns_ips = ["10.0.0.10", "10.0.0.10"] }
  }

  assert {
    condition     = aws_db_instance.this.domain_dns_ips == tolist(["10.0.0.10", "10.0.0.10"])
    error_message = "One domain controller is written twice."
  }
}

run "refuses_oracle_tenant_secret_of_other_region" {
  command = plan

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true, tenant_databases = { a = { name = "SALES", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-west-2:111122223333:secret:shop-prod-orders-db-AbCdEf" } } } }
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.tenant["a"]]
}

run "oracle_26_long_password" {
  command = plan

  providers = { aws = aws.long31 }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "26"
    instance_class = "db.r7i.xlarge"
  }

  assert {
    condition     = aws_db_instance.this.password_wo_version == 1
    error_message = "Oracle 26 takes long passwords."
  }
}

run "refuses_password_ampersand_oracle" {
  command = plan

  providers = { aws = aws.ampersand }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "refuses_password_long_oracle" {
  command = plan

  providers = { aws = aws.long31 }

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master]
}

run "refuses_password_long_tenant" {
  command = plan

  providers = { aws = aws.long31 }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    oracle         = { multi_tenant = true, tenant_databases = { a = { name = "SALES", master_user = { name = "salesadmin", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } } }
  }

  expect_failures = [ephemeral.aws_secretsmanager_secret_version.master, ephemeral.aws_secretsmanager_secret_version.tenant["a"]]
}

run "password_ampersand_sql_server" {
  command = plan

  providers = { aws = aws.ampersand }

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
  }

  assert {
    condition     = aws_db_instance.this.password_wo_version == 1
    error_message = "Only Oracle refuses &."
  }
}

run "refuses_sql_server_with_postgres" {
  command = plan

  variables {
    sql_server = {}
  }

  expect_failures = [var.sql_server]
}

run "refuses_sql_server_collation" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    sql_server     = { collation = "latin" }
  }

  expect_failures = [var.sql_server]
}

run "refuses_sql_server_time_zone" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    sql_server     = { time_zone = "Europe/Berlin" }
  }

  expect_failures = [var.sql_server]
}

run "refuses_sql_server_with_restore" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    restore        = { snapshot_id = "old" }
    sql_server     = { time_zone = "UTC" }
  }

  expect_failures = [var.sql_server]
}

run "refuses_sql_server_restart_name" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    sql_server     = { restart_parameters = ["locks"] }
  }

  expect_failures = [var.sql_server]
}

run "refuses_db2_with_postgres" {
  command = plan

  variables {
    db2 = {}
  }

  expect_failures = [var.db2]
}

run "refuses_db2_without_ids" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.xlarge"
    license_model  = "bring-your-own-license"
  }

  expect_failures = [var.db2]
}

run "refuses_db2_community_without_ids" {
  command = plan

  variables {
    engine         = "db2-ce"
    engine_version = "12.1"
    instance_class = "db.t3.medium"
  }

  expect_failures = [var.db2]
}

run "refuses_db2_one_id" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1" }
  }

  expect_failures = [var.db2]
}

run "refuses_db2_ids_with_marketplace" {
  command = plan

  variables {
    engine         = "db2-se"
    engine_version = "12.1"
    instance_class = "db.r7i.xlarge"
    license_model  = "marketplace-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
  }

  expect_failures = [var.db2]
}

run "refuses_db2_id_letters" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "a", site_id = "1" }
  }

  expect_failures = [var.db2]
}

run "refuses_db2_same_port" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    port           = 50443
  }

  expect_failures = [var.db2]
}

run "refuses_db2_time_zone" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890", time_zone = "UTC+1" }
  }

  expect_failures = [var.db2]
}

run "multi_tenant_running" {
  command   = apply
  state_key = "mtrunning"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    database_name  = "SHOP"
    oracle         = { multi_tenant = true }
  }

  assert {
    condition     = aws_db_instance.this.db_name == "SHOP" && aws_db_instance.this.multi_tenant
    error_message = "The database for the next runs."
  }
}

run "refuses_multi_tenant_other_user" {
  command   = plan
  state_key = "mtrunning"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    database_name  = "SHOP"
    oracle         = { multi_tenant = true }
    master_user    = { name = "somebody", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" }
  }

  expect_failures = [aws_db_instance.this]
}

run "refuses_multi_tenant_other_name" {
  command   = plan
  state_key = "mtrunning"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    database_name  = "OTHER"
    oracle         = { multi_tenant = true }
  }

  expect_failures = [aws_db_instance.this]
}

run "multi_tenant_imported" {
  command   = apply
  state_key = "multi_tenant_imported"

  providers = { aws = aws.oracle }

  variables {
    engine         = "oracle-ee-cdb"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    database_name  = "SHOP"
    oracle         = { multi_tenant = true }
  }

  override_resource {
    target = aws_db_instance.this
    values = { multi_tenant = true, username = "", db_name = "", engine_version_actual = "19.0.0.0.ru-2026-07.rur-2026-07.r1", kms_key_id = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
  }

  assert {
    condition     = aws_db_instance.this.multi_tenant
    error_message = "AWS returns no user and no name after an import, which must not stop the plan."
  }
}

run "refuses_same_alert_labels" {
  command = plan

  variables {
    iam_users = ["a"]
    alerts    = { proxy-ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" } }
    proxy     = { alerts = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" } } }
  }

  expect_failures = [var.alerts]
}

run "proxy_minimal" {
  command   = apply
  state_key = "proxy"

  variables {
    iam_users = ["orders_app"]
    port      = 5433
    proxy     = {}
  }

  assert {
    condition     = output.proxy.id == "shop-prod-orders" && output.proxy.port == 5432 && output.port == 5433 && output.proxy.resource_id == "prx-0123456789abcdef0" && output.proxy.arn == "arn:aws:rds:us-east-1:111122223333:db-proxy:prx-0123456789abcdef0" && output.proxy.endpoint == "shop-prod-orders.proxy-c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    error_message = "The proxy must have the name of the database and the port of the engine."
  }

  assert {
    condition     = jsondecode(output.proxy.user_connect_policy_json["orders_app"]).Statement[0].Resource == ["arn:aws:rds-db:us-east-1:111122223333:dbuser:prx-0123456789abcdef0/orders_app"] && output.connect_policy_json != output.proxy.connect_policy_json
    error_message = "The users of the database must be the users of the proxy."
  }

  assert {
    condition     = output.proxy.role_arn == "arn:aws:iam::111122223333:role/mocked" && length(output.proxy.alarm_arns) == 0 && length(module.role) == 0
    error_message = "The proxy must have its own role, and nothing more."
  }
}

run "proxy_every_field" {
  command   = apply
  state_key = "proxy"

  variables {
    iam_users = ["orders_app"]
    port      = 5433
    replicas  = { reports = {} }
    proxy = {
      name                        = "orders-pool"
      iam_users                   = ["reports"]
      secrets                     = { billing = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", iam_login = false } }
      subnet_ids                  = ["subnet-0a1b2c3d4e5f60004", "subnet-0a1b2c3d4e5f60005"]
      security_group_ids          = ["sg-0a1b2c3d4e5f60002"]
      managed_policy_arns         = ["arn:aws:iam::111122223333:policy/company-baseline"]
      permissions_boundary_arn    = "arn:aws:iam::111122223333:policy/company-boundary"
      pool                        = { max_connections_percent = 60, max_idle_connections_percent = 20, borrow_timeout_seconds = 30, init_query = "SELECT 1" }
      idle_client_timeout_seconds = 600
      logs                        = { retention_days = 14 }
      alarms                      = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts", disabled = ["availability"], thresholds = { pinned = 20 } }
      alerts                      = { ops = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts" } }
    }
  }

  assert {
    condition     = output.proxy.id == "orders-pool" && toset(keys(output.proxy.user_connect_policy_json)) == toset(["reports"])
    error_message = "Own users must reach the proxy."
  }

  assert {
    condition     = toset(keys(output.proxy.alarm_arns)) == toset(["connect_failures", "connections", "login_failures", "pinned"]) && length(output.alarm_arns) == 0
    error_message = "Alarms of the proxy must follow its own input."
  }

  assert {
    condition     = aws_db_instance.this.resource_id == run.proxy_minimal.resource_id
    error_message = "The database must stay."
  }
}

run "proxy_off" {
  command   = apply
  state_key = "proxy"

  variables {
    iam_users = ["orders_app"]
    port      = 5433
  }

  assert {
    condition     = output.proxy == null && length(module.proxy) == 0 && aws_db_instance.this.resource_id == run.proxy_minimal.resource_id
    error_message = "Without proxy, only the proxy must go."
  }
}

run "proxy_on_again" {
  command   = apply
  state_key = "proxy"

  variables {
    iam_users = ["orders_app"]
    port      = 5433
    proxy     = {}
  }

  assert {
    condition     = output.proxy.id == "shop-prod-orders" && aws_db_instance.this.resource_id == run.proxy_minimal.resource_id
    error_message = "The proxy must come back in front of the running database."
  }
}

run "proxy_plan_before_the_database" {
  command   = plan
  state_key = "proxyplan"

  variables {
    iam_users = ["orders_app"]
    proxy     = {}
    replicas  = { reports = {} }
  }

  assert {
    condition     = length(module.proxy) == 1 && output.proxy.id == "shop-prod-orders"
    error_message = "A first plan must know that there is a proxy."
  }
}

run "proxy_with_own_role" {
  command   = apply
  state_key = "proxy_with_own_role"

  variables {
    iam_users = ["orders_app"]
    proxy     = { role = { arn = "arn:aws:iam::111122223333:role/orders-proxy" } }
  }

  assert {
    condition     = output.proxy.role_arn == "arn:aws:iam::111122223333:role/orders-proxy"
    error_message = "Your own role must be used as it is."
  }
}

run "proxy_mysql_with_passwords_only" {
  command   = apply
  state_key = "proxy_mysql_with_passwords_only"

  providers = { aws = aws.mysql }

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    iam_login      = false
    encryption     = "aws_key"
    kms_key_arn    = null
    parameters     = { read_only = "0" }
    proxy          = { secrets = { shop_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } }
  }

  assert {
    condition     = output.proxy.port == 3306 && one(keys(output.proxy.user_connect_policy_json)) == "shop_app"
    error_message = "A proxy with secrets must work without IAM login in the database."
  }
}

run "proxy_mariadb" {
  command   = apply
  state_key = "proxy_mariadb"

  providers = { aws = aws.maria }

  variables {
    engine         = "mariadb"
    engine_version = "11.8"
    iam_users      = ["orders_app"]
    proxy          = { pool = { ignore_set_statements = true } }
  }

  assert {
    condition     = output.proxy.port == 3306
    error_message = "MariaDB must work with a proxy."
  }
}

run "proxy_sql_server_15" {
  command   = apply
  state_key = "proxy_sql_server_15"

  providers = { aws = aws.sql15 }

  variables {
    engine         = "sqlserver-ee"
    engine_version = "15.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    proxy          = { secrets = { shop_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } }
  }

  assert {
    condition     = output.proxy.port == 1433 && length(jsondecode(output.proxy.connect_policy_json).Statement) == 1
    error_message = "SQL Server must work with a password, and apps still log in to the proxy with IAM."
  }
}

run "proxy_sql_server_16" {
  command   = apply
  state_key = "proxy_sql_server_16"

  providers = { aws = aws.sql }

  variables {
    engine         = "sqlserver-web"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    proxy          = { secrets = { shop_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } }
  }

  assert {
    condition     = output.proxy.port == 1433 && length(jsondecode(output.proxy.connect_policy_json).Statement) == 1
    error_message = "SQL Server must work with a password, and apps still log in to the proxy with IAM."
  }
}

run "proxy_nulls" {
  command   = apply
  state_key = "proxy_nulls"

  variables {
    iam_users = ["orders_app"]
    proxy     = { name = null, iam_users = null, secrets = null, subnet_ids = null, security_group_ids = null, role = null, managed_policy_arns = null, permissions_boundary_arn = null, pool = null, idle_client_timeout_seconds = null, logs = null, alarms = null, alerts = null }
  }

  assert {
    condition     = output.proxy.id == "shop-prod-orders"
    error_message = "null fields must use the defaults."
  }
}

run "proxy_after_promotion" {
  command   = apply
  state_key = "replica"

  variables {
    storage   = { size_gb = 100 }
    iam_users = ["orders_app"]
    proxy     = {}
  }

  expect_failures = [check.extended_support]

  assert {
    condition     = output.proxy.id == "shop-prod-orders"
    error_message = "A promoted replica can have a proxy."
  }
}

run "refuses_proxy_no_users" {
  command = plan

  variables {
    proxy = {}
  }

  expect_failures = [var.proxy]
}

run "refuses_proxy_replica_of" {
  command = plan

  variables {
    master_user = null
    replica_of  = { arn = "arn:aws:rds:eu-central-1:111122223333:db:shop-prod-orders" }
    iam_users   = ["a"]
    proxy       = {}
  }

  expect_failures = [var.proxy]
}

run "refuses_proxy_oracle" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    proxy          = { secrets = { shop_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } }
  }

  expect_failures = [var.proxy]
}

run "refuses_proxy_oracle_empty" {
  command = plan

  variables {
    engine         = "oracle-ee"
    engine_version = "19"
    instance_class = "db.r7i.xlarge"
    proxy          = {}
  }

  expect_failures = [var.proxy]
}

run "refuses_proxy_db2" {
  command = plan

  variables {
    engine         = "db2-ae"
    engine_version = "12.1"
    instance_class = "db.r7i.large"
    license_model  = "bring-your-own-license"
    db2            = { customer_id = "1234567", site_id = "1234567890" }
    proxy          = { secrets = { shop_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } }
  }

  expect_failures = [var.proxy]
}

run "refuses_proxy_sql_server_2025" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "17.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    proxy          = { secrets = { shop_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } }
  }

  expect_failures = [var.proxy]
}

run "refuses_proxy_developer" {
  command = plan

  variables {
    engine         = "sqlserver-dev-ee"
    engine_version = "16.00.4325.4.x"
    instance_class = "db.r7i.xlarge"
    updates        = { auto_minor = false }
    proxy          = { secrets = { shop_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } }
  }

  expect_failures = [var.proxy]
}

run "refuses_proxy_sql_server_empty" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    proxy          = {}
  }

  expect_failures = [var.proxy]
}

run "refuses_proxy_sql_server_iam_users" {
  command = plan

  variables {
    engine         = "sqlserver-se"
    engine_version = "16.00"
    instance_class = "db.r7i.xlarge"
    license_model  = "license-included"
    proxy          = { iam_users = ["a"], secrets = { shop_app = { arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-orders-db-AbCdEf" } } }
  }

  expect_failures = [var.proxy]
}

run "refuses_proxy_iam_users_without_login" {
  command = plan

  variables {
    iam_login = false
    proxy     = { iam_users = ["a"] }
  }

  expect_failures = [var.proxy]
}

run "refuses_proxy_read_only_mysql" {
  command = plan

  variables {
    engine         = "mysql"
    engine_version = "8.4"
    iam_users      = ["a"]
    parameters     = { read_only = "1" }
    proxy          = {}
  }

  expect_failures = [var.proxy]
}
