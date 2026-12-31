provider "aws" {
  region = "us-east-1"
}

variables {
  application = "pipe-sbx"
  environment = "dev"
  name        = "main"
}

run "setup_kms" {
  state_key = "kms"

  module {
    source = "../../../security/kms"
  }

  variables {
    name                    = "pipes"
    deletion_window_in_days = 7

    key_policy_statements = {
      logs = {
        principals = { Service = ["logs.us-east-1.amazonaws.com"] }
        actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:us-east-1:*:*"] }]
      }

      events-in-logs = {
        principals = { Service = ["delivery.logs.amazonaws.com"] }
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:us-east-1:*:*"] }]
      }
    }
  }
}

run "setup" {
  state_key = "setup"

  module {
    source = "./tests/sandbox/queues"
  }
}

run "setup_vpc" {
  state_key = "vpc"

  module {
    source = "../../../network/vpc"
  }

  variables {
    cidr_block = "10.90.0.0/24"
    encryption = "aws_key"
    subnets    = { tasks = { type = "isolated", cidr_blocks = { us-east-1a = "10.90.0.0/28" } } }
  }
}

run "stream" {
  state_key = "stream"

  variables {
    name       = "stream"
    encryption = "aws_key"

    event_source = {
      arn    = run.setup.stream_arn
      stream = { retry = { max_attempts = 3 }, split_failed_batches = true, dead_letter_queue = { arn = run.setup.target_arn } }
    }

    target = { arn = run.setup.target_arn }
  }

  assert {
    condition     = startswith(output.arn, "arn:aws:pipes:us-east-1:") && aws_pipes_pipe.this.source_parameters[0].kinesis_stream_parameters[0].batch_size == 10
    error_message = "AWS must start a pipe from a stream, with the rights of its role."
  }
}

run "task" {
  state_key = "task"

  variables {
    name         = "task"
    encryption   = "aws_key"
    event_source = { arn = run.setup.source_arn }

    target = {
      arn = run.setup.cluster_arn

      task = {
        task_definition_arn = run.setup.task_definition_arn
        subnet_ids          = run.setup_vpc.subnet_ids["tasks"]
        propagate_tags      = true
        managed_tags        = true
      }
    }
  }

  assert {
    condition     = startswith(output.arn, "arn:aws:pipes:us-east-1:") && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].propagate_tags == "TASK_DEFINITION" && aws_pipes_pipe.this.target_parameters[0].ecs_task_parameters[0].enable_ecs_managed_tags
    error_message = "AWS must accept a task with its tags, and the rights of the role."
  }
}

run "queue" {
  variables {
    kms_key_arn  = run.setup_kms.arn
    event_source = { arn = run.setup.source_arn, filters = [jsonencode({ body = { kind = ["order"] } })] }
    target       = { arn = run.setup.target_arn, template = "{\"order\": <$.body>}" }
    pipe_logs    = { create = true, level = "TRACE", include_execution_data = true }
    alarms       = { create = true }
  }

  assert {
    condition     = output.id == "pipe-sbx-dev-main" && aws_pipes_pipe.this.log_configuration[0].level == "TRACE" && length(output.alarm_arns) == 4
    error_message = "AWS must accept the key, the filter, the template and the log."
  }
}

run "queue_smaller" {
  variables {
    encryption   = "aws_key"
    event_source = { arn = run.setup.source_arn }
    target       = { arn = run.setup.target_arn }
    paused       = true
  }

  assert {
    condition     = output.arn == run.queue.arn && aws_pipes_pipe.this.desired_state == "STOPPED" && aws_pipes_pipe.this.log_configuration[0].level == "OFF"
    error_message = "The pipe must stay when the log, the key, the filter and the template go."
  }
}

run "no_change" {
  command = plan

  variables {
    encryption   = "aws_key"
    event_source = { arn = run.setup.source_arn }
    target       = { arn = run.setup.target_arn }
    paused       = true
  }

  assert {
    condition     = output.arn == run.queue.arn && length(aws_pipes_pipe.this.log_configuration) == 1
    error_message = "A second plan must keep the pipe, also with the log at OFF."
  }
}
