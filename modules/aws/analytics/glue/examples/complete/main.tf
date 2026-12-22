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

# Key and service role come from the caller's stack. The CRM secret is created in Secrets Manager
# outside this module; the module receives only its ARN. Placeholder ARNs are shown here.
module "orders_catalog" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/glue?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders"
  kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  service_role_arn = "arn:aws:iam::111122223333:role/shop-prod-glue"

  tags = {
    Team = "data"
  }

  catalog_databases = {
    orders_raw = {
      description  = "Raw order files landed by Firehose"
      location_uri = "s3://shop-prod-data/raw/"
    }
    orders_curated = {
      description = "Curated order tables"
    }
  }

  crawlers = {
    raw = {
      database_name = "orders_raw"
      s3_targets = [
        { path = "s3://shop-prod-data/raw/orders/", exclusions = ["**.tmp"] },
      ]
      schedule         = "cron(0 2 * * ? *)"
      table_prefix     = "raw_"
      delete_behavior  = "LOG"
      recrawl_behavior = "CRAWL_NEW_FOLDERS_ONLY"
    }
  }

  connections = {
    crm = {
      description        = "CRM read replica"
      jdbc_url           = "jdbc:postgresql://crm-replica.example.internal:5432/crm"
      secret_arn         = "arn:aws:secretsmanager:us-east-1:111122223333:secret:shop-prod-crm-AbCdEf"
      subnet_id          = "subnet-0123456789abcdef0"
      security_group_ids = ["sg-0123456789abcdef0"]
      availability_zone  = "us-east-1a"
    }
  }

  jobs = {
    curate = {
      script_location     = "s3://shop-prod-scripts/jobs/curate.py"
      worker_type         = "G.2X"
      number_of_workers   = 10
      timeout_minutes     = 240
      max_retries         = 1
      max_concurrent_runs = 2
      default_arguments = {
        "--enable-metrics" = "true"
        "--source_table"   = "orders_raw.raw_orders"
      }
      connections = ["crm"]
    }
  }
}

output "job_names" {
  value = module.orders_catalog.job_names
}
