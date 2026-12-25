locals {
  messages = merge(
    { for key, step in local.by_kind.sns : key => step.sns.message },
    { for key, step in local.by_kind.approval : key => step.approval.message },
  )

  message_text = { for key, text in local.messages : key => startswith(text, "{%") ? "(${trimsuffix(trimprefix(text, "{%"), "%}")})" : jsonencode(text) }

  tasks = merge(
    { for key, step in local.by_kind.lambda : key => {
      resource  = "lambda:invoke"
      arguments = { FunctionName = step.lambda.arn, Payload = jsondecode(coalesce(step.lambda.payload, jsonencode({ input = "{% $input %}", results = "{% $results %}" }))) }
      output    = "{% $exists($states.result.Payload) ? $states.result.Payload : {} %}"
      transient = ["Lambda.AWSLambdaException", "Lambda.ClientExecutionTimeoutException", "Lambda.SdkClientException", "Lambda.ServiceException", "Lambda.TooManyRequestsException"]
    } },

    { for key, step in local.by_kind.glue_job : key => {
      resource  = "glue:startJobRun.sync"
      arguments = { JobName = step.glue_job.name, Arguments = step.glue_job.arguments }
      output    = "{% {'run_id': $states.result.Id, 'seconds': $states.result.ExecutionTime} %}"
      transient = ["Glue.ConcurrentRunsExceededException", "Glue.ThrottlingException"]
    } },

    { for key, step in local.by_kind.athena : key => {
      resource = "athena:startQueryExecution.sync"
      arguments = merge(
        { QueryString = step.athena.saved_query == null ? step.athena.query : var.query.saved_queries[step.athena.saved_query].query, WorkGroup = local.athena_workgroups[coalesce(step.athena.workgroup, "query")] },
        { for database in [try(coalesce(step.athena.database, step.athena.saved_query == null ? null : var.query.saved_queries[step.athena.saved_query].database), null)] : "QueryExecutionContext" => merge(
          { for name in [database] : "Database" => name if name != null },
          { for name in [step.athena.catalog] : "Catalog" => name if name != null },
        ) if database != null || step.athena.catalog != null },
        { for values in [step.athena.parameters] : "ExecutionParameters" => values if length(values) > 0 },
      )
      output    = "{% {'query_id': $states.result.QueryExecution.QueryExecutionId, 'scanned_bytes': $states.result.QueryExecution.Statistics.DataScannedInBytes} %}"
      transient = ["Athena.TooManyRequestsException"]
    } },

    { for key, step in local.by_kind.batch : key => {
      resource = "batch:submitJob.sync"
      arguments = merge(
        { JobName = "${local.rendered_name}-${replace(key, "/", "-")}", JobQueue = step.batch.job_queue_arn, JobDefinition = step.batch.job_definition_arn },
        { for values in [step.batch.parameters] : "Parameters" => values if length(values) > 0 },
        { for size in [step.batch.array_size] : "ArrayProperties" => { Size = size } if size != null },
        { for changed in [length(step.batch.command) + length(step.batch.environment) > 0] : "ContainerOverrides" => merge(
          { for command in [step.batch.command] : "Command" => command if length(command) > 0 },
          { for environment in [step.batch.environment] : "Environment" => [for name, value in environment : { Name = name, Value = value }] if length(environment) > 0 },
        ) if changed },
      )
      output    = "{% {'job_id': $states.result.JobId} %}"
      transient = []
    } },

    { for key, step in local.by_kind.ecs : key => {
      resource = "ecs:runTask.sync"
      arguments = merge(
        {
          Cluster        = step.ecs.cluster_arn
          TaskDefinition = step.ecs.task_definition_arn
          NetworkConfiguration = {
            AwsvpcConfiguration = { Subnets = step.ecs.subnet_ids, SecurityGroups = step.ecs.security_group_ids, AssignPublicIp = "DISABLED" }
          }
        },
        { for spot in [step.ecs.spot] : "CapacityProviderStrategy" => [{ CapacityProvider = "FARGATE_SPOT", Weight = 1 }] if spot },
        { for spot in [step.ecs.spot] : "LaunchType" => "FARGATE" if !spot },
        { for container in [step.ecs.container] : "Overrides" => { ContainerOverrides = [merge(
          { Name = container },
          { for command in [step.ecs.command] : "Command" => command if length(command) > 0 },
          { for environment in [step.ecs.environment] : "Environment" => [for name, value in environment : { Name = name, Value = value }] if length(environment) > 0 },
        )] } if container != null },
      )
      output    = "{% {'task_arn': $states.result.TaskArn} %}"
      transient = ["ECS.ServerException", "ECS.ThrottlingException"]
    } },

    { for key, step in local.by_kind.pipeline : key => {
      resource = "states:startExecution.sync:2"
      arguments = {
        StateMachineArn = step.pipeline.arn
        Input           = merge(jsondecode(step.pipeline.input), { AWS_STEP_FUNCTIONS_STARTED_BY_EXECUTION_ID = "{% $states.context.Execution.Id %}" })
      }
      output    = "{% $exists($states.result.Output) ? $states.result.Output : {} %}"
      transient = []
    } },

    { for key, step in local.by_kind.http : key => {
      resource = "http:invoke"
      arguments = merge(
        { ApiEndpoint = step.http.url, Method = step.http.method, InvocationConfig = { ConnectionArn = step.http.connection_arn } },
        { for headers in [step.http.headers] : "Headers" => headers if length(headers) > 0 },
        { for query in [step.http.query] : "QueryParameters" => query if length(query) > 0 },
        { for body in [step.http.body] : "RequestBody" => jsondecode(body) if body != null },
      )
      output    = "{% {'status': $states.result.StatusCode, 'body': $states.result.ResponseBody} %}"
      transient = ["States.Http.StatusCode.429", "States.Http.StatusCode.502", "States.Http.StatusCode.503", "States.Http.StatusCode.504", "States.Http.Socket"]
    } },

    { for key, step in local.by_kind.sns : key => {
      resource  = "sns:publish"
      arguments = merge({ TopicArn = step.sns.topic_arn, Message = "{% ${local.message_text[key]} %}" }, { for subject in [step.sns.subject] : "Subject" => subject if subject != null })
      output    = "{% {'message_id': $states.result.MessageId} %}"
      transient = []
    } },

    { for key, step in local.by_kind.approval : key => {
      resource = "sns:publish.waitForTaskToken"
      arguments = {
        TopicArn = step.approval.topic_arn
        Subject  = step.approval.subject
        Message  = "{% ${local.message_text[key]} & '\\n\\nYes: aws stepfunctions send-task-success --task-output {} --task-token ' & $states.context.Task.Token & '\\n\\nNo: aws stepfunctions send-task-failure --error Refused --task-token ' & $states.context.Task.Token %}"
      }
      output    = "{% $states.result %}"
      transient = []
    } },

    { for key, step in local.by_kind.sqs : key => {
      resource = "sqs:sendMessage"
      arguments = merge(
        { QueueUrl = "https://sqs.${split(":", step.sqs.queue_arn)[3]}.${data.aws_partition.current.dns_suffix}/${split(":", step.sqs.queue_arn)[4]}/${split(":", step.sqs.queue_arn)[5]}", MessageBody = step.sqs.message },
        { for group in [step.sqs.message_group_id] : "MessageGroupId" => group if group != null },
      )
      output    = "{% {'message_id': $states.result.MessageId} %}"
      transient = []
    } },

    { for key, step in local.by_kind.event : key => {
      resource  = "events:putEvents"
      arguments = { Entries = [{ EventBusName = step.event.bus_arn, Source = step.event.source, DetailType = step.event.detail_type, Detail = jsondecode(step.event.detail) }] }
      output    = "{% {'event_id': $states.result.Entries[0].EventId} %}"
      transient = []
    } },

    { for key, step in local.by_kind.aws_api : key => {
      resource  = step.aws_api.wait_for_result ? "${step.aws_api.service}:${step.aws_api.action}.sync" : "aws-sdk:${step.aws_api.service}:${step.aws_api.action}"
      arguments = jsondecode(step.aws_api.arguments)
      output    = "{% $states.result %}"
      transient = []
    } },
  )

  retriers = {
    for key, step in local.steps : key => concat(
      [for errors in [try(local.tasks[key].transient, [])] : { ErrorEquals = errors, IntervalSeconds = 30, MaxAttempts = 5, BackoffRate = 2, MaxDelaySeconds = 300, JitterStrategy = "FULL" } if length(errors) > 0],
      [for count in [step.retries] : { ErrorEquals = ["States.ALL"], IntervalSeconds = step.retry_wait_seconds, MaxAttempts = count, BackoffRate = 2, MaxDelaySeconds = 86400 } if count > 0],
    )
  }

  loops = merge(
    { for key, step in local.by_kind.glue_crawler : key => {
      output = "{% $states.result[0] %}"
      states = {
        "${key} start" = {
          Type      = "Task"
          Resource  = "arn:${local.partition}:states:::aws-sdk:glue:startCrawler"
          Arguments = { Name = step.glue_crawler.name }
          Assign    = { started = "{% $millis() %}" }
          Retry     = [{ ErrorEquals = ["Glue.CrawlerRunningException"], IntervalSeconds = 60, MaxAttempts = 30, BackoffRate = 1 }]
          Next      = "${key} wait"
        }
        "${key} wait" = { Type = "Wait", Seconds = 30, Next = "${key} look" }
        "${key} look" = {
          Type      = "Task"
          Resource  = "arn:${local.partition}:states:::aws-sdk:glue:getCrawler"
          Arguments = { Name = step.glue_crawler.name }
          Output    = "{% {'working': $states.result.Crawler.State != 'READY', 'status': $states.result.Crawler.LastCrawl.Status, 'message': $states.result.Crawler.LastCrawl.ErrorMessage} %}"
          Retry     = [{ ErrorEquals = ["States.TaskFailed"], IntervalSeconds = 10, MaxAttempts = 5, BackoffRate = 2 }]
          Next      = "${key} check"
        }
        "${key} check" = {
          Type = "Choice"
          Choices = [
            { Condition = "{% $not($states.input.working) and $states.input.status = 'SUCCEEDED' %}", Next = "${key} done" },
            { Condition = "{% $not($states.input.working) %}", Next = "${key} broken" },
            { Condition = "{% $millis() - $started > ${step.seconds * 1000} %}", Next = "${key} late" },
          ]
          Default = "${key} wait"
        }
        "${key} done"   = { Type = "Succeed", Output = { status = "SUCCEEDED" } }
        "${key} broken" = { Type = "Fail", Error = "CrawlerFailed", Cause = "{% $exists($states.input.message) ? $states.input.message : 'The crawler did not succeed.' %}" }
        "${key} late"   = { Type = "Fail", Error = "States.Timeout", Cause = "The crawler still works after the timeout of the step." }
      }
    } },

    { for key, step in local.by_kind.redshift : key => {
      output = "{% $states.result[0] %}"
      states = {
        "${key} start" = {
          Type     = "Task"
          Resource = "arn:${local.partition}:states:::aws-sdk:redshiftdata:executeStatement"
          Arguments = merge(
            { Sql = step.redshift.sql, Database = step.redshift.database, StatementName = "${local.rendered_name}-${replace(key, "/", "-")}" },
            { for workgroup in [step.redshift.workgroup] : "WorkgroupName" => workgroup.name if workgroup != null },
            { for cluster in [step.redshift.cluster] : "ClusterIdentifier" => cluster.name if cluster != null },
            { for secret in [step.redshift.secret_arn] : "SecretArn" => secret if secret != null },
          )
          Assign = { started = "{% $millis() %}", statement = "{% $states.result.Id %}" }
          Next   = "${key} wait"
        }
        "${key} wait" = { Type = "Wait", Seconds = 15, Next = "${key} look" }
        "${key} look" = {
          Type      = "Task"
          Resource  = "arn:${local.partition}:states:::aws-sdk:redshiftdata:describeStatement"
          Arguments = { Id = "{% $statement %}" }
          Output    = "{% {'status': $states.result.Status, 'rows': $states.result.ResultRows, 'message': $states.result.Error} %}"
          Retry     = [{ ErrorEquals = ["States.TaskFailed"], IntervalSeconds = 10, MaxAttempts = 5, BackoffRate = 2 }]
          Next      = "${key} check"
        }
        "${key} check" = {
          Type = "Choice"
          Choices = [
            { Condition = "{% $states.input.status = 'FINISHED' %}", Next = "${key} done" },
            { Condition = "{% $states.input.status in ['FAILED', 'ABORTED'] %}", Next = "${key} broken" },
            { Condition = "{% $millis() - $started > ${step.seconds * 1000} %}", Next = "${key} late" },
          ]
          Default = "${key} wait"
        }
        "${key} done"   = { Type = "Succeed", Output = "{% {'statement_id': $statement, 'rows': $states.input.rows} %}" }
        "${key} broken" = { Type = "Fail", Error = "StatementFailed", Cause = "{% $exists($states.input.message) ? $states.input.message : 'The statement did not finish.' %}" }
        "${key} late"   = { Type = "Fail", Error = "States.Timeout", Cause = "The statement still runs after the timeout of the step." }
      }
    } },
  )

  works = merge(
    { for key, task in local.tasks : key => merge(
      { Type = "Task", Resource = "arn:${local.partition}:states:::${task.resource}", Arguments = task.arguments, TimeoutSeconds = local.steps[key].seconds },
      { for retriers in [local.retriers[key]] : "Retry" => retriers if length(retriers) > 0 },
    ) },
    { for key, loop in local.loops : key => merge(
      { Type = "Parallel", Branches = [{ StartAt = "${key} start", States = loop.states }] },
      { for retriers in [local.retriers[key]] : "Retry" => retriers if length(retriers) > 0 },
    ) },
    { for key, step in local.by_kind.wait : key => { Type = "Wait", Seconds = step.wait.seconds } },
  )

  outputs = {
    for key, step in local.steps : key => step.output != null ? step.output : try(local.tasks[key].output, local.loops[key].output, "{% {'waited': true} %}")
  }

  catchers = {
    for key, step in local.steps : key => {
      for policy in [step.on_failure] : "Catch" => [{
        ErrorEquals = ["States.ALL"]
        Output      = { (step.label) = "{% {'failed': true, 'error': $states.errorOutput.Error, 'cause': $states.errorOutput.Cause} %}" }
        Next        = "${key} failed"
      }] if policy == "continue"
    }
  }

  main_states = merge(
    { for key, step in local.steps : key => merge(local.works[key], { Output = { (step.label) = local.outputs[key] }, End = true }, local.catchers[key]) if step.for_each == null },
    { for key, step in local.steps : key => merge(
      {
        Type           = "Map"
        Items          = jsondecode(startswith(step.for_each.items, "{%") ? jsonencode(step.for_each.items) : step.for_each.items)
        MaxConcurrency = step.for_each.max_parallel
        ItemProcessor = {
          ProcessorConfig = { Mode = "INLINE" }
          StartAt         = "${key} item"
          States = {
            "${key} item" = { Type = "Pass", Assign = { item = "{% $states.input %}" }, Next = "${key} run" }
            "${key} run"  = merge(local.works[key], { Output = local.outputs[key], End = true })
          }
        }
        Output = { (step.label) = "{% $states.result %}" }
        End    = true
      },
      local.catchers[key],
    ) if step.for_each != null },
  )

  branches = {
    for key, step in local.steps : key => {
      StartAt = step.when == null ? key : "${key} when"
      States = merge(
        { for name in [key] : name => local.main_states[key] },
        { for name in [key] : "${name} when" => { Type = "Choice", Choices = [{ Condition = step.when, Next = name }], Default = "${name} skipped" } if step.when != null },
        { for name in [key] : "${name} skipped" => { Type = "Pass", Output = { (step.label) = { skipped = true } }, End = true } if step.when != null },
        { for name in [key] : "${name} failed" => { Type = "Pass", End = true } if step.on_failure == "continue" },
      )
    }
  }

  success_stages = [for stage in var.stages : stage if stage.run_on == "success"]
  failure_stages = [for stage in var.stages : stage if stage.run_on == "failure"]
  on_stage_error = length(local.failure_stages) > 0 ? local.failure_stages[0].name : "Failed"

  stage_order = concat(
    [for index, stage in local.success_stages : { name = stage.name, steps = keys(stage.steps), next = try(local.success_stages[index + 1].name, "Done"), cleanup = false }],
    [for index, stage in local.failure_stages : { name = stage.name, steps = keys(stage.steps), next = try(local.failure_stages[index + 1].name, "Failed"), cleanup = true }],
  )

  stage_states = {
    for stage in local.stage_order : stage.name => {
      Type     = "Parallel"
      Branches = [for label in stage.steps : local.branches["${stage.name}/${label}"]]
      Assign   = { results = "{% $merge([$results, {'${stage.name}': $merge($states.result)}]) %}" }
      Output   = {}
      Next     = stage.next
      Catch = [merge(
        { ErrorEquals = ["States.ALL"], Output = {}, Next = stage.cleanup ? "Failed" : local.on_stage_error },
        { for cleanup in [stage.cleanup] : "Assign" => { error = "{% {'stage': '${stage.name}', 'name': $states.errorOutput.Error, 'cause': $exists($states.errorOutput.Cause) ? $substring($states.errorOutput.Cause, 0, 10000) : ''} %}" } if !cleanup },
      )]
    }
  }

  overlap_states = {
    for name, state in {
      "Look for older runs" = {
        Type      = "Task"
        Resource  = "arn:${local.partition}:states:::aws-sdk:sfn:listExecutions"
        Arguments = { StateMachineArn = "{% $states.context.StateMachine.Id %}", StatusFilter = "RUNNING", MaxResults = 1000 }
        Output    = "{% ($id := $states.context.Execution.Id; $all := $states.result.Executions; $me := $all[ExecutionArn = $id]; {'listed': $exists($me), 'older': $count($all[ExecutionArn != $id and ($toMillis(StartDate) < $toMillis($me.StartDate) or (StartDate = $me.StartDate and ExecutionArn < $id))]) > 0}) %}"
        Retry     = [{ ErrorEquals = ["States.ALL"], IntervalSeconds = 10, MaxAttempts = 10, BackoffRate = 2, MaxDelaySeconds = 300, JitterStrategy = "FULL" }]
        Next      = "Is an older run working"
      }
      "Is an older run working" = {
        Type = "Choice"
        Choices = concat(
          [{ Condition = "{% $states.input.listed and $not($states.input.older) %}", Next = local.success_stages[0].name }],
          [for skips in [var.overlap == "skip"] : { Condition = "{% $states.input.listed %}", Next = "Skipped" } if skips],
        )
        Default = "Wait for older runs"
      }
      "Wait for older runs" = { Type = "Wait", Seconds = 60, Next = "Look for older runs" }
      "Skipped"             = { Type = "Succeed", Output = { skipped = true } }
    } : name => state if var.overlap == "skip" || (var.overlap == "wait" && name != "Skipped")
  }

  definition = jsonencode({
    Comment        = "Made by analytics/pipeline. Change it in Terraform."
    QueryLanguage  = "JSONata"
    TimeoutSeconds = var.timeout_minutes * 60
    StartAt        = "Start"
    States = merge(
      {
        Start  = { Type = "Pass", Assign = { input = "{% $states.input %}", results = {} }, Output = {}, Next = var.overlap == "allow" ? local.success_stages[0].name : "Look for older runs" }
        Done   = { Type = "Succeed", Output = "{% $results %}" }
        Failed = { Type = "Fail", Error = "{% $error.name %}", Cause = "{% 'Stage ' & $error.stage & ': ' & $error.cause %}" }
      },
      local.overlap_states,
      local.stage_states,
    )
  })
}
