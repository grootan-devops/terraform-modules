mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_glue_crawler" {
    defaults = {
      arn = "arn:aws:glue:us-east-1:111122223333:crawler/shop-dev-orders-raw"
    }
  }

  mock_resource "aws_glue_job" {
    defaults = {
      arn = "arn:aws:glue:us-east-1:111122223333:job/shop-dev-orders-load"
    }
  }

  mock_resource "aws_glue_connection" {
    defaults = {
      arn = "arn:aws:glue:us-east-1:111122223333:connection/shop-dev-orders-crm"
    }
  }
}

variables {
  application      = "shop"
  environment      = "dev"
  name             = "orders"
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  service_role_arn = "arn:aws:iam::111122223333:role/shop-dev-glue"
  catalog_databases = {
    orders_raw = {
      description  = "Raw order data"
      location_uri = "s3://shop-dev-data/raw/"
    }
  }
  crawlers = {
    raw = {
      database_name = "orders_raw"
      s3_targets = [
        { path = "s3://shop-dev-data/raw/orders/" },
      ]
      schedule = "cron(0 2 * * ? *)"
    }
  }
  connections = {
    crm = {
      jdbc_url   = "jdbc:postgresql://crm.example.internal:5432/crm"
      secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-crm-AbCdEf"
      subnet_id  = "subnet-0123456789abcdef0"
    }
  }
  jobs = {
    load = {
      script_location = "s3://shop-dev-scripts/jobs/load.py"
      connections     = ["crm"]
      default_arguments = {
        "--enable-metrics" = "true"
      }
    }
  }
}

# ---------------------------------------------------------------------------
# Defaults and naming
# ---------------------------------------------------------------------------

run "defaults" {
  command = apply

  assert {
    condition     = aws_glue_crawler.this["raw"].name == "shop-dev-orders-raw"
    error_message = "Crawler name must be <application>-<environment>-<name>-<key>."
  }

  assert {
    condition     = aws_glue_job.this["load"].name == "shop-dev-orders-load"
    error_message = "Job name must be <application>-<environment>-<name>-<key>."
  }

  assert {
    condition     = aws_glue_security_configuration.this.encryption_configuration[0].cloudwatch_encryption[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
    error_message = "Security configuration must encrypt CloudWatch logs with kms_key_arn."
  }

  assert {
    condition     = aws_glue_security_configuration.this.encryption_configuration[0].s3_encryption[0].s3_encryption_mode == "SSE-KMS"
    error_message = "Security configuration must use SSE-KMS for S3 writes."
  }

  assert {
    condition     = aws_glue_crawler.this["raw"].security_configuration == aws_glue_security_configuration.this.name
    error_message = "Crawlers must reference the module security configuration."
  }

  assert {
    condition     = aws_glue_connection.this["crm"].connection_properties["SECRET_ID"] == "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-crm-AbCdEf"
    error_message = "A JDBC connection must pass the secret ARN as SECRET_ID."
  }

  assert {
    condition     = !contains(keys(aws_glue_connection.this["crm"].connection_properties), "PASSWORD") && !contains(keys(aws_glue_connection.this["crm"].connection_properties), "USERNAME")
    error_message = "A connection must not carry USERNAME or PASSWORD, so no secret reaches state."
  }

  assert {
    condition     = aws_glue_job.this["load"].connections == ["shop-dev-orders-crm"]
    error_message = "A job must reference its connections by rendered name."
  }

  assert {
    condition = aws_glue_crawler.this["raw"].tags == tomap({
      Application = "shop"
      Environment = "dev"
      Name        = "shop-dev-orders-raw"
      ManagedBy   = "Terraform"
    })
    error_message = "Crawler tags must be the four mandatory tags with Name overridden."
  }

  assert {
    condition     = aws_glue_data_catalog_encryption_settings.this.data_catalog_encryption_settings[0].encryption_at_rest[0].catalog_encryption_mode == "SSE-KMS"
    error_message = "Data Catalog encryption must be SSE-KMS."
  }
}

run "job_defaults" {
  command = plan

  assert {
    condition     = aws_glue_job.this["load"].glue_version == "5.0" && aws_glue_job.this["load"].worker_type == "G.1X" && aws_glue_job.this["load"].number_of_workers == 2
    error_message = "Job defaults must be Glue 5.0, G.1X and 2 workers."
  }
}

# ---------------------------------------------------------------------------
# Validation (negative tests)
# ---------------------------------------------------------------------------

run "reject_alias_key" {
  command = plan

  variables {
    kms_key_arn = "alias/shop-dev"
  }

  expect_failures = [var.kms_key_arn]
}

run "reject_secret_in_default_arguments" {
  command = plan

  variables {
    jobs = {
      load = {
        script_location   = "s3://shop-dev-scripts/jobs/load.py"
        default_arguments = { "--db_password" = "x" }
      }
    }
  }

  expect_failures = [var.jobs]
}

run "reject_flex_on_streaming" {
  command = plan

  variables {
    jobs = {
      stream = {
        script_location = "s3://shop-dev-scripts/jobs/stream.py"
        command_name    = "gluestreaming"
        execution_class = "FLEX"
      }
    }
  }

  expect_failures = [var.jobs]
}

run "reject_non_jdbc_url" {
  command = plan

  variables {
    connections = {
      crm = {
        jdbc_url   = "postgresql://crm.example.internal/crm"
        secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-dev-crm-AbCdEf"
      }
    }
  }

  expect_failures = [var.connections]
}

run "reject_plain_password_as_secret" {
  command = plan

  variables {
    connections = {
      crm = {
        jdbc_url   = "jdbc:postgresql://crm.example.internal:5432/crm"
        secret_arn = "postgres-password-123"
      }
    }
  }

  expect_failures = [var.connections]
}

run "reject_unknown_connection_on_job" {
  command = plan

  variables {
    jobs = {
      load = {
        script_location = "s3://shop-dev-scripts/jobs/load.py"
        connections     = ["missing"]
      }
    }
  }

  expect_failures = [aws_glue_job.this]
}

run "reject_bad_crawler_recrawl" {
  command = plan

  variables {
    crawlers = {
      raw = {
        database_name    = "orders_raw"
        s3_targets       = [{ path = "s3://shop-dev-data/raw/" }]
        recrawl_behavior = "CRAWL_SOME"
      }
    }
  }

  expect_failures = [var.crawlers]
}

run "reject_long_name" {
  command = plan

  variables {
    name = "ordersordersordersordersordersordersordersordersordersordersordersordersordersordersordersorders"
  }

  expect_failures = [var.name]
}
