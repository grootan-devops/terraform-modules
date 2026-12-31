provider "aws" {}

variables {
  application = "pipeline-sbx"
  environment = "dev"
  name        = "test"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../security/kms"
  }

  variables {
    deletion_window_in_days = 7
  }
}

run "setup_topic" {
  state_key = "topic"

  module {
    source = "../../integration/sns"
  }

  variables {
    kms_key_arn = run.setup_kms.arn
  }
}

run "every_simple_block" {
  variables {
    kms_key_arn  = run.setup_kms.arn
    kms_key_arns = [run.setup_kms.arn]

    query = {
      create        = true
      encryption    = "aws_key"
      force_destroy = true
      saved_queries = { one = { database = "default", query = "SELECT 1" } }
    }

    stages = [
      {
        name = "first"
        steps = {
          pause = { wait = { seconds = 1 } }
          sql   = { athena = { saved_query = "one" } }
          list  = { aws_api = { service = "sts", action = "getCallerIdentity", statements = { Who = { actions = ["sts:GetCallerIdentity"], resources = ["*"] } } } }
        }
      },
      {
        name = "second"
        steps = {
          tell = { sns = { topic_arn = run.setup_topic.arn, message = "{% 'Account ' & $results.first.list.Account %}" }, when = "{% $exists($results.first.sql.query_id) %}" }
          many = { sns = { topic_arn = run.setup_topic.arn, message = "{% 'Number ' & $string($item) %}" }, for_each = { items = jsonencode([1, 2, 3]) }, retries = 1, on_failure = "continue" }
        }
      },
      { name = "cleanup", run_on = "failure", steps = { tell = { sns = { topic_arn = run.setup_topic.arn, message = "{% $error.cause %}" } } } },
    ]

    triggers = {
      yearly = { schedule = { expression = "cron(0 0 1 1 ? *)" }, enabled = false }
      files  = { s3 = { bucket = "pipeline-sbx-no-such-bucket", prefix = "landing/", suffix = ".csv" }, enabled = false }
    }

    alarms = { create = true }
  }

  assert {
    condition     = startswith(output.arn, "arn:") && length(output.alarm_arns) == 3
    error_message = "AWS must accept the workflow, its role, the triggers, the workgroup and the alarms."
  }
}

run "other_blocks_are_accepted" {
  state_key = "blocks"

  variables {
    name        = "blocks"
    encryption  = "aws_key"
    kms_key_arn = null
    overlap     = "skip"

    stages = [
      {
        name = "all"
        steps = {
          crawl = { glue_crawler = { name = "no-such-crawler" } }
          job   = { glue_job = { name = "no-such-job" } }
          sql   = { redshift = { sql = "SELECT 1", database = "dev", workgroup = { name = "none", arn = "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/none" } } }
          ask   = { approval = { topic_arn = run.setup_topic.arn, message = "Go on?" } }
        }
      },
    ]
  }

  assert {
    condition     = output.approver_policy_json != null
    error_message = "AWS checks the definition when it is made."
  }
}
