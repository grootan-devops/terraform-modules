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
  region = "eu-west-1"
}

locals {
  account_id = "111122223333"
  topic_arn  = "arn:aws:sns:eu-west-1:111122223333:shop-prod-orders"
  code       = "s3://shop-prod-code/orders"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values = [
          "arn:aws:logs:eu-west-1:${local.account_id}:log-group:/aws/glue/shop-prod-*",
          "arn:aws:logs:eu-west-1:${local.account_id}:log-group:/aws/lambda/shop-prod-*",
          "arn:aws:logs:eu-west-1:${local.account_id}:log-group:/aws/vendedlogs/step-functions/shop-prod-*",
        ]
      }]
    }

    tables = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:eu-west-1:${local.account_id}:bucket/shop-prod-orders/*"] }]
    }

    topic = {
      principals = { Service = ["events.amazonaws.com", "sns.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringEquals", variable = "kms:EncryptionContext:aws:sns:topicArn", values = [local.topic_arn] }]
    }
  }

  service_principals = {
    log-delivery = {
      service            = "delivery.logs.amazonaws.com"
      actions            = ["kms:Decrypt"]
      encryption_context = { SourceArn = "arn:aws:logs:eu-west-1:${local.account_id}:*" }
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }
}

module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:${local.account_id}:alarm:*" }

  policy_statements = {
    Alerts = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "orders-files"
  kms_key_arn   = module.kms.arn
  notifications = { eventbridge = true }
}

module "tables" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
  namespaces  = { bronze = {}, silver = {}, gold = {} }
}

module "scraper" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "scraper"
  runtime               = "python3.14"
  timeout               = 900
  kms_key_arn           = module.kms.arn
  environment_variables = { LANDING = "s3://${module.files.name}/landing/" }

  inline_policies = {
    write-landing = jsonencode({
      Version = "2012-10-17"
      Statement = [
        { Effect = "Allow", Action = ["s3:PutObject"], Resource = ["${module.files.arn}/landing/*"] },
        { Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = [module.kms.arn] },
      ]
    })
  }
}

module "glue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/glue?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn

  jobs = {
    bronze = {
      description = "Reads the landed pages and adds the load date"
      script      = "${local.code}/bronze.py"
      access = {
        read_s3       = ["${module.files.arn}/landing/"]
        table_buckets = { orders = { arn = module.tables.arn, write = ["bronze"] } }
      }
    }

    silver = {
      description = "Cleans, removes duplicates and checks the quality. Bad rows go to quarantine"
      script      = "${local.code}/silver.py"
      arguments   = { "--quarantine" = "s3://${module.files.name}/quarantine/" }
      access = {
        write_s3      = ["${module.files.arn}/quarantine/"]
        table_buckets = { orders = { arn = module.tables.arn, read = ["bronze"], write = ["silver"] } }
      }
    }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/pipeline?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "orders"
  tags         = { Team = "data" }
  encryption   = "customer_key"
  kms_key_arn  = module.kms.arn
  kms_key_arns = [module.kms.arn]

  overlap         = "wait"
  timeout_minutes = 720

  triggers = {
    nightly = {
      schedule = { expression = "cron(0 2 * * ? *)", timezone = "Europe/Berlin", flexible_window_minutes = 15 }
      input    = jsonencode({ pages = ["books", "music", "games"] })
    }

    partner = {
      s3      = { bucket = module.files.name, prefix = "partner/", suffix = ".csv" }
      input   = jsonencode({ pages = [] })
      enabled = true
    }
  }

  stages = [
    {
      name = "extract"
      steps = {
        website = {
          lambda     = { arn = module.scraper.alias_arn, payload = jsonencode({ page = "{% $item %}", run = "{% $states.context.Execution.Name %}" }) }
          for_each   = { items = "{% $input.pages %}", max_parallel = 5 }
          retries    = 3
          on_failure = "continue"
        }
      }
    },
    {
      name  = "bronze"
      steps = { orders = { glue_job = { name = module.glue.job_names["bronze"] }, retries = 1, retry_wait_seconds = 60 } }
    },
    {
      name  = "silver"
      steps = { orders = { glue_job = { name = module.glue.job_names["silver"], arguments = { "--run" = "{% $states.context.Execution.Name %}" } }, timeout_minutes = 60 } }
    },
    {
      name  = "gold"
      steps = { sales = { athena = { saved_query = "build sales", catalog = "s3tablescatalog/${module.tables.name}" } } }
    },
    {
      name = "tell"
      steps = {
        team = {
          sns  = { topic_arn = module.topic.arn, subject = "Orders are ready", message = "{% 'New sales in gold. Read: ' & $string($results.gold.sales.scanned_bytes) & ' bytes' %}" }
          when = "{% $not($results.extract.website.failed = true) %}"
        }
      }
    },
    {
      name   = "failed"
      run_on = "failure"
      steps  = { team = { sns = { topic_arn = module.topic.arn, subject = "Orders failed", message = "{% 'Stage ' & $error.stage & ': ' & $error.cause %}" } } }
    },
  ]

  query = {
    create        = true
    encryption    = "aws_key"
    max_scan_gb   = 50
    force_destroy = false

    access = {
      table_buckets = { orders = { arn = module.tables.arn, namespaces = ["silver", "gold"], kms_key_arn = module.kms.arn } }
    }

    saved_queries = {
      "build sales" = {
        database    = "gold"
        description = "Sums up the sales of each day. The pipeline runs it"
        query       = "INSERT INTO sales SELECT day, sum(total) AS total FROM \"s3tablescatalog/shop-prod-orders\".silver.orders WHERE day = current_date GROUP BY day"
      }
      "last week" = {
        database = "gold"
        query    = "SELECT * FROM sales WHERE day > current_date - interval '7' day ORDER BY day"
      }
    }
  }

  managed_policy_arns      = []
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  execution_logs           = { create = true, level = "ERROR", include_data = false, retention_in_days = 3 }
  tracing_enabled          = false

  alarms = {
    create        = true
    sns_topic_arn = module.topic.arn
    disabled      = ["throttled"]
    thresholds    = { slow = 14400 }
  }

  alerts = {
    team = { sns_topic_arn = module.topic.arn, events = ["aborted", "timed_out"], enabled = true }
  }
}

module "analyst" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "analyst"

  trusted_principals = {
    account = { account_ids = [local.account_id] }
  }

  inline_policies = {
    query = { json = module.orders.query_user_policy_json }
    start = { json = module.orders.start_policy_json }
  }
}

module "finance" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/athena?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "finance"
  encryption  = "aws_key"
}

module "monthly" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/pipeline?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "monthly"
  encryption  = "aws_key"
  role        = { arn = "arn:aws:iam::111122223333:role/finance-pipeline" }

  workgroups = {
    finance = { name = module.finance.name, policy_json = module.finance.writer_policy_json }
  }

  triggers = {
    monthly = { schedule = { expression = "cron(0 6 1 * ? *)", timezone = "Europe/Berlin" } }
  }

  stages = [
    {
      name  = "report"
      steps = { revenue = { athena = { workgroup = "finance", database = "gold", query = "SELECT sum(total) FROM sales" } } }
    },
  ]
}
