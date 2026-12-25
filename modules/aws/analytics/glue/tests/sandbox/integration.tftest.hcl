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
      files = { database = "raw", format = "json", location = "s3://${run.setup_bucket.name}/files/", columns = [{ name = "id", type = "string" }] }
    }

    crawlers = { files = { database = "raw", s3 = [{ path = "s3://${run.setup_bucket.name}/files/" }] } }

    jobs = {
      a      = { script = "s3://${run.setup_bucket.name}/a.py", access = { read_s3 = ["${run.setup_bucket.arn}/files/"], write_databases = ["raw"] } }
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
  }

  assert {
    condition     = output.table_names["orders"] == "glue_sbx_dev_test_raw.orders" && startswith(output.job_arns["a"], "arn:") && length(output.alarm_arns) == 3
    error_message = "AWS must accept the tables, the jobs, the triggers and the alarms."
  }

  assert {
    condition     = aws_glue_job.this["a"].worker_type == "G.1X.GRAVITON"
    error_message = "Without worker_type AWS must take the Arm worker."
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
