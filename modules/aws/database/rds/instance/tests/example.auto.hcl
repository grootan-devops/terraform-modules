override_resource {
  target = module.orders_database.aws_db_instance.this
  values = {
    address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
    availability_zone        = "us-east-1a"
    engine                   = "postgres"
    engine_lifecycle_support = "open-source-rds-extended-support"
    engine_version_actual    = "17.5"
    kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    resource_id              = "db-ABCDEFGHIJKL01234"
    username                 = "dbadmin"
  }
}

override_resource {
  target = module.orders_test_database.aws_db_instance.this
  values = {
    address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
    availability_zone        = "us-east-1a"
    engine                   = "postgres"
    engine_lifecycle_support = "open-source-rds-extended-support"
    engine_version_actual    = "17.5"
    kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    resource_id              = "db-ABCDEFGHIJKL01234"
    username                 = "dbadmin"
  }
}

override_resource {
  target = module.orders_database_oregon.aws_db_instance.this
  values = {
    address                  = "shop-prod-orders.c1a2b3c4d5e6.us-west-2.rds.amazonaws.com"
    arn                      = "arn:aws:rds:us-west-2:111122223333:db:shop-prod-orders"
    availability_zone        = "us-west-2a"
    engine                   = "postgres"
    engine_lifecycle_support = "open-source-rds-extended-support"
    engine_version_actual    = "17.5"
    kms_key_id               = "arn:aws:kms:us-west-2:111122223333:key/11111111-1111-4111-8111-111111111111"
    resource_id              = "db-ABCDEFGHIJKL01234"
    username                 = "dbadmin"
  }
}

override_resource {
  target = module.blog_database.aws_db_instance.this
  values = {
    address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
    availability_zone        = "us-east-1a"
    engine                   = "postgres"
    engine_lifecycle_support = "open-source-rds-extended-support"
    engine_version_actual    = "8.4.5"
    kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    resource_id              = "db-ABCDEFGHIJKL01234"
    username                 = "dbadmin"
  }
}

override_resource {
  target = module.erp_database.aws_db_instance.this
  values = {
    address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
    availability_zone        = "us-east-1a"
    engine                   = "postgres"
    engine_lifecycle_support = "open-source-rds-extended-support"
    engine_version_actual    = "19.0.0.0.ru-2026-10.rur-2026-10.r1"
    kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    resource_id              = "db-ABCDEFGHIJKL01234"
    username                 = "dbadmin"
  }
}

override_resource {
  target = module.billing_database.aws_db_instance.this
  values = {
    address                  = "shop-prod-orders.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-orders"
    availability_zone        = "us-east-1a"
    engine                   = "postgres"
    engine_lifecycle_support = "open-source-rds-extended-support"
    engine_version_actual    = "16.00.4210.1.v1"
    kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    resource_id              = "db-ABCDEFGHIJKL01234"
    username                 = "dbadmin"
  }
}

override_resource {
  target = module.ledger_database.aws_db_instance.this
  values = {
    address                  = "shop-prod-ledger.c1a2b3c4d5e6.us-east-1.rds.amazonaws.com"
    arn                      = "arn:aws:rds:us-east-1:111122223333:db:shop-prod-ledger"
    availability_zone        = "us-east-1a"
    engine                   = "db2-se"
    engine_lifecycle_support = "open-source-rds-extended-support"
    engine_version_actual    = "12.1.4.0.sb00080714.r1"
    kms_key_id               = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    resource_id              = "db-ABCDEFGHIJKL01234"
    username                 = "ledgeradmin"
  }
}
