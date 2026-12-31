provider "aws" {}

variables {
  application = "glue-sbx"
  environment = "dev"
  name        = "test"
  encryption  = "aws_key"
}

run "setup_bucket" {
  state_key = "bucket"

  module {
    source = "../../storage/s3/standard"
  }

  variables {
    force_destroy = true
  }
}

run "setup_table" {
  state_key = "table"

  module {
    source = "../../database/dynamodb"
  }

  variables {
    partition_key       = { name = "id" }
    deletion_protection = false
  }
}

run "setup_secret" {
  state_key = "secret"

  module {
    source = "../../security/secrets-manager"
  }

  variables {
    recovery_window_in_days = 0
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }
}

run "glue" {
  variables {
    databases = { raw = {} }

    tables = {
      orders = {
        database     = "raw"
        location     = "s3://${run.setup_bucket.name}/orders/"
        columns      = [{ name = "id", type = "long", required = true }, { name = "placed", type = "timestamptz" }]
        partition_by = [{ column = "placed", transform = "day" }]
      }

      visits = {
        database    = "raw"
        location    = "s3://${run.setup_bucket.name}/visits/"
        columns     = [{ name = "id", type = "long", required = true }, { name = "page", type = "string" }, { name = "at", type = "timestamptz" }]
        sort_by     = [{ column = "at", direction = "desc", nulls = "last" }, { column = "page" }]
        key_columns = ["id"]
        optimize    = { every_hours = 48, compaction = { strategy = "sort", min_files = 50, min_deletes = 10 } }
      }

      places = {
        database = "raw"
        location = "s3://${run.setup_bucket.name}/places/"
        columns  = [{ name = "lat", type = "double" }, { name = "lon", type = "double" }]
        sort_by  = [{ column = "lat" }, { column = "lon" }]
        optimize = { every_hours = 3, compaction = { strategy = "z-order" } }
      }

      days = {
        database = "raw"
        location = "s3://${run.setup_bucket.name}/days/"
        columns  = [{ name = "at", type = "timestamptz" }]
        sort_by  = [{ column = "at", transform = "day" }]
        optimize = { every_hours = 168, compaction = {} }
      }

      files = { database = "raw", format = "json", location = "s3://${run.setup_bucket.name}/files/", columns = [{ name = "id", type = "string" }] }
    }

    connections = { shop = { url = "jdbc:postgresql://shop.example.com:5432/shop", secret = { arn = run.setup_secret.arn } } }

    crawlers = {
      files = { database = "raw", s3 = [{ path = "s3://${run.setup_bucket.name}/files/" }] }
      table = { database = "raw", dynamodb = [{ table = run.setup_table.name, scan_all = false, scan_rate = 0.5 }] }
      shop  = { database = "raw", jdbc = [{ connection = "shop", path = "shop/public/%", metadata = ["COMMENTS", "RAWTYPES"] }] }
    }

    jobs = {
      a      = { script = "s3://${run.setup_bucket.name}/a.py", late_after_minutes = 30, fixed_arguments = { "--stage" = "sandbox" }, access = { read_s3 = ["${run.setup_bucket.arn}/files/"], write_databases = ["raw"] } }
      small  = { script = "s3://${run.setup_bucket.name}/a.py", flex = true, workers = 2 }
      stream = { script = "s3://${run.setup_bucket.name}/a.py", type = "streaming", worker_type = "G.025X", workers = 2, maintenance_window = "Sun:3" }
    }

    quality_rules = { orders = { rules = "Rules = [ IsComplete \"id\" ]", table = { database = "raw", name = "orders" } } }
    workflows     = { nightly = {} }
    schemas       = { order = { definition = "{\"type\":\"record\",\"name\":\"order\",\"fields\":[{\"name\":\"id\",\"type\":\"string\"}]}" } }

    triggers = {
      start = { workflow = "nightly", jobs = ["a"] }
      then  = { workflow = "nightly", after = { jobs = ["a"] }, crawlers = ["files"] }
      event = { jobs = ["small"], schedule = "cron(0 2 1 1 ? *)", enabled = false }
    }

    alarms = { create = true }
    alerts = { late = { sns_topic_arn = run.setup_topic.arn, events = ["job_late"] } }
  }

  assert {
    condition     = output.table_names["orders"] == "glue_sbx_dev_test_raw.orders" && startswith(output.job_arns["a"], "arn:") && length(output.alarm_arns) == 3
    error_message = "AWS must accept the tables, the jobs, the triggers and the alarms."
  }

  assert {
    condition     = aws_glue_job.this["a"].worker_type == "G.1X.GRAVITON"
    error_message = "Without worker_type AWS must take the Arm worker."
  }

  assert {
    condition     = aws_glue_job.this["a"].notification_property[0].notify_delay_after == 30 && aws_glue_job.this["a"].non_overridable_arguments["--stage"] == "sandbox" && length(output.alert_rule_arns) == 1
    error_message = "AWS must keep when a run is late, the fixed argument and the alert for it."
  }

  assert {
    condition     = aws_glue_catalog_table_optimizer.compaction["visits"].configuration[0].compaction_configuration[0].iceberg_configuration[0].strategy == "sort" && aws_glue_catalog_table_optimizer.compaction["places"].configuration[0].compaction_configuration[0].iceberg_configuration[0].strategy == "z-order" && aws_glue_catalog_table_optimizer.retention["visits"].configuration[0].retention_configuration[0].iceberg_configuration[0].run_rate_in_hours == 48
    error_message = "AWS must keep how files are joined and how often it cleans up."
  }

  assert {
    condition     = aws_glue_crawler.this["table"].dynamodb_target[0].scan_rate == 0.5 && length(aws_glue_crawler.this["shop"].jdbc_target[0].enable_additional_metadata) == 2
    error_message = "AWS must keep the settings of the crawlers for DynamoDB and the database."
  }
}

run "glue_no_change" {
  command = plan

  variables {
    databases = { raw = {} }

    tables = {
      orders = {
        database     = "raw"
        location     = "s3://${run.setup_bucket.name}/orders/"
        columns      = [{ name = "id", type = "long", required = true }, { name = "placed", type = "timestamptz" }]
        partition_by = [{ column = "placed", transform = "day" }]
      }

      visits = {
        database    = "raw"
        location    = "s3://${run.setup_bucket.name}/visits/"
        columns     = [{ name = "id", type = "long", required = true }, { name = "page", type = "string" }, { name = "at", type = "timestamptz" }]
        sort_by     = [{ column = "at", direction = "desc", nulls = "last" }, { column = "page" }]
        key_columns = ["id"]
        optimize    = { every_hours = 48, compaction = { strategy = "sort", min_files = 50, min_deletes = 10 } }
      }

      places = {
        database = "raw"
        location = "s3://${run.setup_bucket.name}/places/"
        columns  = [{ name = "lat", type = "double" }, { name = "lon", type = "double" }]
        sort_by  = [{ column = "lat" }, { column = "lon" }]
        optimize = { every_hours = 3, compaction = { strategy = "z-order" } }
      }

      days = {
        database = "raw"
        location = "s3://${run.setup_bucket.name}/days/"
        columns  = [{ name = "at", type = "timestamptz" }]
        sort_by  = [{ column = "at", transform = "day" }]
        optimize = { every_hours = 168, compaction = {} }
      }

      files = { database = "raw", format = "json", location = "s3://${run.setup_bucket.name}/files/", columns = [{ name = "id", type = "string" }] }
    }

    connections = { shop = { url = "jdbc:postgresql://shop.example.com:5432/shop", secret = { arn = run.setup_secret.arn } } }

    crawlers = {
      files = { database = "raw", s3 = [{ path = "s3://${run.setup_bucket.name}/files/" }] }
      table = { database = "raw", dynamodb = [{ table = run.setup_table.name, scan_all = false, scan_rate = 0.5 }] }
      shop  = { database = "raw", jdbc = [{ connection = "shop", path = "shop/public/%", metadata = ["COMMENTS", "RAWTYPES"] }] }
    }

    jobs = {
      a      = { script = "s3://${run.setup_bucket.name}/a.py", late_after_minutes = 30, fixed_arguments = { "--stage" = "sandbox" }, access = { read_s3 = ["${run.setup_bucket.arn}/files/"], write_databases = ["raw"] } }
      small  = { script = "s3://${run.setup_bucket.name}/a.py", flex = true, workers = 2 }
      stream = { script = "s3://${run.setup_bucket.name}/a.py", type = "streaming", worker_type = "G.025X", workers = 2, maintenance_window = "Sun:3" }
    }

    quality_rules = { orders = { rules = "Rules = [ IsComplete \"id\" ]", table = { database = "raw", name = "orders" } } }
    workflows     = { nightly = {} }
    schemas       = { order = { definition = "{\"type\":\"record\",\"name\":\"order\",\"fields\":[{\"name\":\"id\",\"type\":\"string\"}]}" } }

    triggers = {
      start = { workflow = "nightly", jobs = ["a"] }
      then  = { workflow = "nightly", after = { jobs = ["a"] }, crawlers = ["files"] }
      event = { jobs = ["small"], schedule = "cron(0 2 1 1 ? *)", enabled = false }
    }

    alarms = { create = true }
    alerts = { late = { sns_topic_arn = run.setup_topic.arn, events = ["job_late"] } }
  }

  assert {
    condition     = output.job_arns == run.glue.job_arns && output.table_names == run.glue.table_names
    error_message = "A second plan must keep the jobs and the tables."
  }
}

run "only_the_database" {
  command = plan

  variables {
    databases = { raw = {} }
  }

  assert {
    condition     = output.database_names["raw"] == run.glue.database_names["raw"]
    error_message = "The database must stay when everything else goes."
  }
}
