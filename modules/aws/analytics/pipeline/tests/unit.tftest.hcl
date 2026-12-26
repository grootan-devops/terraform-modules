variables {
  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  stages = [
    { name = "extract", steps = { scrape = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:scrape:live" } } } },
    { name = "clean", steps = { orders = { glue_job = { name = "shop-dev-orders" } } } },
  ]
}

mock_provider "aws" {
  mock_data "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e", key_state = "Enabled", enabled = true, key_usage = "ENCRYPT_DECRYPT", key_spec = "SYMMETRIC_DEFAULT", key_manager = "CUSTOMER", aws_account_id = "111122223333" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "eu-west-1" }
  }

  mock_resource "aws_sfn_state_machine" {
    defaults = { id = "arn:aws:states:eu-west-1:111122223333:stateMachine:shop-dev-orders", arn = "arn:aws:states:eu-west-1:111122223333:stateMachine:shop-dev-orders" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_iam_policy" {
    defaults = { arn = "arn:aws:iam::111122223333:policy/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_scheduler_schedule" {
    defaults = { arn = "arn:aws:scheduler:eu-west-1:111122223333:schedule/mocked/mocked" }
  }

  mock_resource "aws_scheduler_schedule_group" {
    defaults = { arn = "arn:aws:scheduler:eu-west-1:111122223333:schedule-group/mocked" }
  }

  mock_resource "aws_pipes_pipe" {
    defaults = { arn = "arn:aws:pipes:eu-west-1:111122223333:pipe/mocked" }
  }

  mock_resource "aws_athena_workgroup" {
    defaults = { arn = "arn:aws:athena:eu-west-1:111122223333:workgroup/shop-dev-orders" }
  }
}

run "defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = jsondecode(local.definition).QueryLanguage == "JSONata" && jsondecode(local.definition).TimeoutSeconds == 86400 && jsondecode(local.definition).StartAt == "Start" && jsonencode(sort(keys(jsondecode(local.definition).States))) == jsonencode(["Done", "Failed", "Is an older run working", "Look for older runs", "Start", "Wait for older runs", "clean", "extract"])
    error_message = "Two stages, the look for older runs, and the two ends."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.Start.Assign) == jsonencode({ input = "{% $states.input %}", results = {} }) && jsondecode(local.definition).States.Start.Next == "Look for older runs" && jsondecode(local.definition).States["Is an older run working"].Choices[0].Next == "extract" && jsondecode(local.definition).States["Is an older run working"].Default == "Wait for older runs" && jsondecode(local.definition).States["Wait for older runs"].Next == "Look for older runs"
    error_message = "A new run waits for older ones."
  }

  assert {
    condition     = length(setsubtract(flatten([for state in values(jsondecode(local.definition).States) : concat([for next in [try(state.Next, null), try(state.Default, null)] : next if next != null], [for choice in try(state.Choices, []) : choice.Next], [for catch in try(state.Catch, []) : catch.Next])]), keys(jsondecode(local.definition).States))) == 0
    error_message = "Every state that is named must exist."
  }

  assert {
    condition     = jsondecode(local.definition).States.extract.Type == "Parallel" && jsondecode(local.definition).States.extract.Next == "clean" && jsondecode(local.definition).States.clean.Next == "Done" && length(jsondecode(local.definition).States.extract.Branches) == 1 && jsondecode(local.definition).States.extract.Assign.results == "{% $merge([$results, {'extract': $merge($states.result)}]) %}"
    error_message = "The next stage waits for all steps, and results are kept."
  }

  assert {
    condition     = jsondecode(local.definition).States.extract.Catch[0].Next == "Failed" && jsonencode(jsondecode(local.definition).States.extract.Catch[0].ErrorEquals) == jsonencode(["States.ALL"]) && strcontains(jsondecode(local.definition).States.extract.Catch[0].Assign.error, "'stage': 'extract'") && jsondecode(local.definition).States.Failed.Type == "Fail"
    error_message = "A failed stage ends the run."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.extract.Branches[0]) == jsonencode({ StartAt = "extract/scrape", States = { "extract/scrape" = { Arguments = { FunctionName = "arn:aws:lambda:eu-west-1:111122223333:function:scrape:live", Payload = { input = "{% $input %}", results = "{% $results %}" } }, End = true, Output = { scrape = "{% $exists($states.result.Payload) ? $states.result.Payload : {} %}" }, Resource = "arn:aws:states:::lambda:invoke", Retry = [{ BackoffRate = 2, ErrorEquals = ["Lambda.AWSLambdaException", "Lambda.ClientExecutionTimeoutException", "Lambda.SdkClientException", "Lambda.ServiceException", "Lambda.TooManyRequestsException"], IntervalSeconds = 30, JitterStrategy = "FULL", MaxAttempts = 5, MaxDelaySeconds = 300 }], TimeoutSeconds = 7200, Type = "Task" } } })
    error_message = "A Lambda step is one task."
  }

  assert {
    condition     = jsondecode(local.definition).States.clean.Branches[0].States["clean/orders"].Resource == "arn:aws:states:::glue:startJobRun.sync" && jsonencode(jsondecode(local.definition).States.clean.Branches[0].States["clean/orders"].Arguments) == jsonencode({ Arguments = {}, JobName = "shop-dev-orders" })
    error_message = "A Glue step waits for the job."
  }

  assert {
    condition     = jsonencode(local.access.functions) == jsonencode(["arn:aws:lambda:eu-west-1:111122223333:function:scrape:live"]) && jsonencode(keys(local.policy_statements)) == jsonencode(["LookForOlderRuns", "RunGlueJobs"]) && jsonencode(local.policy_statements.RunGlueJobs.resources) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:job/shop-dev-orders"]) && jsonencode(local.policy_statements.LookForOlderRuns.resources) == jsonencode(["arn:aws:states:eu-west-1:111122223333:stateMachine:shop-dev-orders"])
    error_message = "The role may use only what the steps name."
  }

  assert {
    condition     = length(module.schedules) + length(module.rules) + length(module.pipes) + length(module.query) + length(aws_iam_policy.athena) + length(output.alarm_arns) == 0 && output.query_workgroup_name == null && output.query_user_policy_json == null && output.approver_policy_json == null
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.arn == "arn:aws:states:eu-west-1:111122223333:stateMachine:shop-dev-orders" && output.id == output.arn && output.role_arn == "arn:aws:iam::111122223333:role/mocked" && strcontains(output.start_policy_json, "states:StartExecution")
    error_message = "The outputs must be there."
  }
}

run "every_kind" {
  command   = apply
  state_key = "all"

  override_resource {
    target = aws_iam_policy.athena["team"]
    values = { arn = "arn:aws:iam::111122223333:policy/team" }
  }

  variables {
    kms_key_arns = ["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"]
    workgroups   = { team = { name = "team", policy_json = jsonencode({ Version = "2012-10-17", Statement = [] }) } }

    query = {
      create        = true
      encryption    = "aws_key"
      saved_queries = { totals = { database = "gold", query = "SELECT 1" } }
      access        = { table_buckets = { lake = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake", namespaces = ["gold"] } } }
    }

    stages = [
      {
        name = "one"
        steps = {
          crawl  = { glue_crawler = { name = "files" }, timeout_minutes = 10 }
          server = { redshift = { sql = "CALL x()", database = "dw", workgroup = { name = "dw", arn = "arn:aws:redshift-serverless:eu-west-1:111122223333:workgroup/a1" } } }
          nodes  = { redshift = { sql = "CALL y()", database = "dw", cluster = { name = "big", arn = "arn:aws:redshift:eu-west-1:111122223333:cluster:big" } } }
          login  = { redshift = { sql = "CALL z()", database = "dw", cluster = { name = "big", arn = "arn:aws:redshift:eu-west-1:111122223333:cluster:big" }, secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:dw-a1b2c3" } } }
          jobs   = { batch = { job_queue_arn = "arn:aws:batch:eu-west-1:111122223333:job-queue/q", job_definition_arn = "arn:aws:batch:eu-west-1:111122223333:job-definition/d", command = ["run"], environment = { DAY = "{% $input.day %}" }, parameters = { a = "b" }, array_size = 5 } }
          plain  = { batch = { job_queue_arn = "arn:aws:batch:eu-west-1:111122223333:job-queue/q", job_definition_arn = "arn:aws:batch:eu-west-1:111122223333:job-definition/d:3" } }
          task   = { ecs = { cluster_arn = "arn:aws:ecs:eu-west-1:111122223333:cluster/c", task_definition_arn = "arn:aws:ecs:eu-west-1:111122223333:task-definition/t", role_arns = ["arn:aws:iam::111122223333:role/t"], subnet_ids = ["subnet-1"], security_group_ids = ["sg-1"], container = "app", command = ["go"], environment = { A = "b" }, spot = true } }
          simple = { ecs = { cluster_arn = "arn:aws:ecs:eu-west-1:111122223333:cluster/c", task_definition_arn = "arn:aws:ecs:eu-west-1:111122223333:task-definition/t", subnet_ids = ["subnet-1"], security_group_ids = ["sg-1"] } }
        }
      },
      {
        name = "two"
        steps = {
          saved = { athena = { saved_query = "totals", catalog = "s3tablescatalog/lake", parameters = ["1"] } }
          sql   = { athena = { query = "SELECT 2", workgroup = "team" } }
          child = { pipeline = { arn = "arn:aws:states:eu-west-1:111122223333:stateMachine:other", input = jsonencode({ day = "{% $input.day %}" }) } }
          call  = { http = { url = "{% 'https://api.example.com/orders/' & $input.id %}", allowed_url = "https://api.example.com/orders/*", connection_arn = "arn:aws:events:eu-west-1:111122223333:connection/api/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f", method = "POST", headers = { a = "b" }, query = { c = "d" }, body = jsonencode({ e = 1 }) } }
          queue = { sqs = { queue_arn = "arn:aws:sqs:eu-west-1:111122223333:done.fifo", message = "{% $string($results) %}", message_group_id = "a" } }
          tell  = { event = { bus_arn = "arn:aws:events:eu-west-1:111122223333:event-bus/shop", source = "shop.data", detail_type = "Ready", detail = jsonencode({ day = "{% $input.day %}" }) } }
          note  = { sns = { topic_arn = "arn:aws:sns:eu-west-1:111122223333:data", message = "It's \"done\"", subject = "Data" } }
          pause = { wait = { seconds = 5 } }
          ask   = { approval = { topic_arn = "arn:aws:sns:eu-west-1:111122223333:data", message = "{% 'Rows: ' & $string($results.one.server.rows) %}" } }
          train = { aws_api = { service = "sagemaker", action = "createTrainingJob", wait_for_result = true, arguments = jsonencode({ TrainingJobName = "x" }), statements = { Train = { actions = ["sagemaker:CreateTrainingJob"], resources = ["arn:aws:sagemaker:eu-west-1:111122223333:training-job/x"] } } } }
          sdk   = { aws_api = { service = "emrserverless", action = "startJobRun", statements = { Start = { actions = ["emr-serverless:StartJobRun"], resources = ["*"] } } } }
        }
      },
    ]
  }

  assert {
    condition     = jsondecode(local.definition).States.one.Branches[0].States["one/crawl"].Type == "Parallel" && jsonencode(jsondecode(local.definition).States.one.Branches[0].States["one/crawl"].Output) == jsonencode({ crawl = "{% $states.result[0] %}" }) && jsondecode(local.definition).States.one.Branches[0].States["one/crawl"].Branches[0].States["one/crawl start"].Resource == "arn:aws:states:::aws-sdk:glue:startCrawler" && jsondecode(local.definition).States.one.Branches[0].States["one/crawl"].Branches[0].States["one/crawl start"].Next == "one/crawl wait" && jsondecode(local.definition).States.one.Branches[0].States["one/crawl"].Branches[0].States["one/crawl wait"].Next == "one/crawl look" && jsondecode(local.definition).States.one.Branches[0].States["one/crawl"].Branches[0].States["one/crawl look"].Next == "one/crawl check" && jsondecode(local.definition).States.one.Branches[0].States["one/crawl"].Branches[0].States["one/crawl check"].Default == "one/crawl wait"
    error_message = "A crawler is started and watched."
  }

  assert {
    condition     = jsonencode([for choice in jsondecode(local.definition).States.one.Branches[0].States["one/crawl"].Branches[0].States["one/crawl check"].Choices : choice.Next]) == jsonencode(["one/crawl done", "one/crawl broken", "one/crawl late"]) && strcontains(jsondecode(local.definition).States.one.Branches[0].States["one/crawl"].Branches[0].States["one/crawl check"].Choices[2].Condition, "600000")
    error_message = "It ends as done, broken or late."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.one.Branches[5].States["one/server"].Branches[0].States["one/server start"].Arguments) == jsonencode({ Database = "dw", Sql = "CALL x()", StatementName = "shop-dev-orders-one-server", WorkgroupName = "dw" }) && jsondecode(local.definition).States.one.Branches[5].States["one/server"].Branches[0].States["one/server start"].Assign.statement == "{% $states.result.Id %}" && jsondecode(local.definition).States.one.Branches[5].States["one/server"].Branches[0].States["one/server look"].Arguments.Id == "{% $statement %}"
    error_message = "SQL runs in Redshift Serverless."
  }

  assert {
    condition     = jsondecode(local.definition).States.one.Branches[2].States["one/login"].Branches[0].States["one/login start"].Arguments.SecretArn == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:dw-a1b2c3" && jsondecode(local.definition).States.one.Branches[3].States["one/nodes"].Branches[0].States["one/nodes start"].Arguments.ClusterIdentifier == "big"
    error_message = "SQL runs in a cluster, with or without a secret."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.one.Branches[1].States["one/jobs"].Arguments) == jsonencode({ ArrayProperties = { Size = 5 }, ContainerOverrides = { Command = ["run"], Environment = [{ Name = "DAY", Value = "{% $input.day %}" }] }, JobDefinition = "arn:aws:batch:eu-west-1:111122223333:job-definition/d", JobName = "shop-dev-orders-one-jobs", JobQueue = "arn:aws:batch:eu-west-1:111122223333:job-queue/q", Parameters = { a = "b" } }) && jsonencode(sort(keys(jsondecode(local.definition).States.one.Branches[4].States["one/plain"].Arguments))) == jsonencode(["JobDefinition", "JobName", "JobQueue"]) && jsondecode(local.definition).States.one.Branches[4].States["one/plain"].Resource == "arn:aws:states:::batch:submitJob.sync"
    error_message = "Batch gets only what is set."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.one.Branches[7].States["one/task"].Arguments) == jsonencode({ CapacityProviderStrategy = [{ CapacityProvider = "FARGATE_SPOT", Weight = 1 }], Cluster = "arn:aws:ecs:eu-west-1:111122223333:cluster/c", NetworkConfiguration = { AwsvpcConfiguration = { AssignPublicIp = "DISABLED", SecurityGroups = ["sg-1"], Subnets = ["subnet-1"] } }, Overrides = { ContainerOverrides = [{ Command = ["go"], Environment = [{ Name = "A", Value = "b" }], Name = "app" }] }, TaskDefinition = "arn:aws:ecs:eu-west-1:111122223333:task-definition/t" }) && jsondecode(local.definition).States.one.Branches[6].States["one/simple"].Arguments.LaunchType == "FARGATE" && !can(jsondecode(local.definition).States.one.Branches[6].States["one/simple"].Arguments.Overrides)
    error_message = "ECS runs one task, without a public address."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.two.Branches[6].States["two/saved"].Arguments) == jsonencode({ ExecutionParameters = ["1"], QueryExecutionContext = { Catalog = "s3tablescatalog/lake", Database = "gold" }, QueryString = "SELECT 1", WorkGroup = "shop-dev-orders" }) && jsonencode(jsondecode(local.definition).States.two.Branches[8].States["two/sql"].Arguments) == jsonencode({ QueryString = "SELECT 2", WorkGroup = "team" })
    error_message = "A saved query brings its SQL and database."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.two.Branches[2].States["two/child"].Arguments) == jsonencode({ Input = { AWS_STEP_FUNCTIONS_STARTED_BY_EXECUTION_ID = "{% $states.context.Execution.Id %}", day = "{% $input.day %}" }, StateMachineArn = "arn:aws:states:eu-west-1:111122223333:stateMachine:other" }) && jsondecode(local.definition).States.two.Branches[2].States["two/child"].Resource == "arn:aws:states:::states:startExecution.sync:2" && jsondecode(local.definition).States.two.Branches[2].States["two/child"].TimeoutSeconds == 86400
    error_message = "Another pipeline runs and is waited for."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.two.Branches[1].States["two/call"].Arguments) == jsonencode({ ApiEndpoint = "{% 'https://api.example.com/orders/' & $input.id %}", Headers = { a = "b" }, InvocationConfig = { ConnectionArn = "arn:aws:events:eu-west-1:111122223333:connection/api/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f" }, Method = "POST", QueryParameters = { c = "d" }, RequestBody = { e = 1 } })
    error_message = "An API is called with its connection."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.two.Branches[5].States["two/queue"].Arguments) == jsonencode({ MessageBody = "{% $string($results) %}", MessageGroupId = "a", QueueUrl = "https://sqs.eu-west-1.amazonaws.com/111122223333/done.fifo" }) && jsonencode(jsondecode(local.definition).States.two.Branches[9].States["two/tell"].Arguments.Entries) == jsonencode([{ Detail = { day = "{% $input.day %}" }, DetailType = "Ready", EventBusName = "arn:aws:events:eu-west-1:111122223333:event-bus/shop", Source = "shop.data" }])
    error_message = "Messages go to a queue and a bus."
  }

  assert {
    condition     = jsondecode(local.definition).States.two.Branches[3].States["two/note"].Arguments.Message == "{% \"It's \\\"done\\\"\" %}" && jsondecode(local.definition).States.two.Branches[3].States["two/note"].Arguments.Subject == "Data" && jsonencode(jsondecode(local.definition).States.two.Branches[4].States["two/pause"]) == jsonencode({ End = true, Output = { pause = "{% {'waited': true} %}" }, Seconds = 5, Type = "Wait" })
    error_message = "Quotes in a text must not break it, and a wait has no task."
  }

  assert {
    condition     = jsondecode(local.definition).States.two.Branches[0].States["two/ask"].Resource == "arn:aws:states:::sns:publish.waitForTaskToken" && startswith(jsondecode(local.definition).States.two.Branches[0].States["two/ask"].Arguments.Message, "{% ( 'Rows: ' & $string($results.one.server.rows) ) & ") && strcontains(jsondecode(local.definition).States.two.Branches[0].States["two/ask"].Arguments.Message, "--task-token ' & $states.context.Task.Token") && jsondecode(local.definition).States.two.Branches[0].States["two/ask"].TimeoutSeconds == 86400
    error_message = "An approval waits for an answer."
  }

  assert {
    condition     = jsondecode(local.definition).States.two.Branches[10].States["two/train"].Resource == "arn:aws:states:::sagemaker:createTrainingJob.sync" && jsondecode(local.definition).States.two.Branches[7].States["two/sdk"].Resource == "arn:aws:states:::aws-sdk:emrserverless:startJobRun" && jsonencode(jsondecode(local.definition).States.two.Branches[7].States["two/sdk"].Arguments) == jsonencode({})
    error_message = "Every other service works too."
  }

  assert {
    condition     = jsonencode(sort(keys(local.policy_statements))) == jsonencode(["LoginToRedshiftCluster", "LoginToRedshiftServerless", "LookAtBatchJobs", "LookAtRedshiftSql", "LookForOlderRuns", "ReadRedshiftSecrets", "RunGlueCrawlers", "RunRedshiftSql", "StopBatchJobs", "SubmitBatchJobs", "TwoSdkStart", "TwoTrainTrain", "WaitForBatchJobs"])
    error_message = "One statement for each right."
  }

  assert {
    condition     = jsonencode(local.policy_statements.LoginToRedshiftCluster.resources) == jsonencode(["arn:aws:redshift:eu-west-1:111122223333:dbname:big/dw"]) && jsonencode(local.policy_statements.LookAtRedshiftSql.conditions) == jsonencode([{ test = "StringEquals", values = ["$${aws:userid}"], variable = "redshift-data:statement-owner-iam-userid" }]) && contains(local.policy_statements.SubmitBatchJobs.resources, "arn:aws:batch:eu-west-1:111122223333:job-definition/d:*") && contains(local.policy_statements.SubmitBatchJobs.resources, "arn:aws:batch:eu-west-1:111122223333:job-definition/d:3") && jsonencode(local.policy_statements.RunGlueCrawlers.resources) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:crawler/files"])
    error_message = "Rights must name the resource."
  }

  assert {
    condition     = jsonencode(local.access) == jsonencode({ ecs_tasks = [{ cluster_arn = "arn:aws:ecs:eu-west-1:111122223333:cluster/c", role_arns = [], task_definition_arn = "arn:aws:ecs:eu-west-1:111122223333:task-definition/t" }, { cluster_arn = "arn:aws:ecs:eu-west-1:111122223333:cluster/c", role_arns = ["arn:aws:iam::111122223333:role/t"], task_definition_arn = "arn:aws:ecs:eu-west-1:111122223333:task-definition/t" }], event_buses = ["arn:aws:events:eu-west-1:111122223333:event-bus/shop"], functions = [], http_endpoints = { TwoCall = { connection_arn = "arn:aws:events:eu-west-1:111122223333:connection/api/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f", methods = ["POST"], url = "https://api.example.com/orders/*" } }, kms_keys = ["arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"], queues = ["arn:aws:sqs:eu-west-1:111122223333:done.fifo"], state_machines = ["arn:aws:states:eu-west-1:111122223333:stateMachine:other"], topics = ["arn:aws:sns:eu-west-1:111122223333:data", "arn:aws:sns:eu-west-1:111122223333:data"] })
    error_message = "The workflow module gets every ARN."
  }

  assert {
    condition     = jsonencode(sort(keys(aws_iam_policy.athena))) == jsonencode(["query", "team"]) && output.query_workgroup_name == "shop-dev-orders" && strcontains(output.query_user_policy_json, "athena:") && local.query_encryption == "aws_key" && strcontains(output.approver_policy_json, "states:SendTaskSuccess")
    error_message = "Athena rights come from the workgroups."
  }
}

run "control" {
  command   = apply
  state_key = "all"

  variables {
    overlap         = "allow"
    timeout_minutes = 30

    stages = [
      {
        name = "work"
        steps = {
          many  = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f", payload = jsonencode({ page = "{% $item %}" }) }, for_each = { items = "{% $input.pages %}", max_parallel = 3 }, retries = 2, retry_wait_seconds = 5, on_failure = "continue", output = "{% $states.result.Payload.count %}" }
          crawl = { glue_crawler = { name = "files" }, for_each = { items = jsonencode([1, 2]) }, retries = 1 }
          maybe = { glue_job = { name = "j", arguments = { "--day" = "{% $input.day %}" } }, when = "{% $input.full = true %}", timeout_minutes = 5 }
        }
      },
      { name = "undo", run_on = "failure", steps = { tell = { sns = { topic_arn = "arn:aws:sns:eu-west-1:111122223333:data", message = "{% 'Failed in ' & $error.stage %}" } } } },
      { name = "after", run_on = "failure", steps = { pause = { wait = { seconds = 1 } } } },
    ]
  }

  assert {
    condition     = jsondecode(local.definition).States.Start.Next == "work" && jsonencode(sort(keys(jsondecode(local.definition).States))) == jsonencode(["Done", "Failed", "Start", "after", "undo", "work"]) && jsondecode(local.definition).TimeoutSeconds == 1800
    error_message = "With allow nothing looks for older runs."
  }

  assert {
    condition     = jsondecode(local.definition).States.work.Next == "Done" && jsondecode(local.definition).States.work.Catch[0].Next == "undo" && jsondecode(local.definition).States.undo.Next == "after" && jsondecode(local.definition).States.after.Next == "Failed" && jsondecode(local.definition).States.undo.Catch[0].Next == "Failed" && !can(jsondecode(local.definition).States.undo.Catch[0].Assign)
    error_message = "Failure stages run only after an error, and the run still fails."
  }

  assert {
    condition     = jsondecode(local.definition).States.work.Branches[1].States["work/many"].Type == "Map" && jsondecode(local.definition).States.work.Branches[1].States["work/many"].Items == "{% $input.pages %}" && jsondecode(local.definition).States.work.Branches[1].States["work/many"].MaxConcurrency == 3 && jsonencode(jsondecode(local.definition).States.work.Branches[1].States["work/many"].ItemProcessor.States["work/many item"]) == jsonencode({ Assign = { item = "{% $states.input %}" }, Next = "work/many run", Type = "Pass" }) && jsondecode(local.definition).States.work.Branches[1].States["work/many"].ItemProcessor.ProcessorConfig.Mode == "INLINE"
    error_message = "A list runs the step for each item."
  }

  assert {
    condition     = jsondecode(local.definition).States.work.Branches[1].States["work/many"].ItemProcessor.States["work/many run"].Output == "{% $states.result.Payload.count %}" && jsonencode(jsondecode(local.definition).States.work.Branches[1].States["work/many"].ItemProcessor.States["work/many run"].Retry[1]) == jsonencode({ BackoffRate = 2, ErrorEquals = ["States.ALL"], IntervalSeconds = 5, MaxAttempts = 2, MaxDelaySeconds = 86400 }) && !can(jsondecode(local.definition).States.work.Branches[1].States["work/many"].ItemProcessor.States["work/many run"].Catch)
    error_message = "Retries are for one item."
  }

  assert {
    condition     = jsondecode(local.definition).States.work.Branches[1].States["work/many"].Catch[0].Next == "work/many failed" && strcontains(jsondecode(local.definition).States.work.Branches[1].States["work/many"].Catch[0].Output.many, "'failed': true") && jsonencode(jsondecode(local.definition).States.work.Branches[1].States["work/many failed"]) == jsonencode({ End = true, Type = "Pass" })
    error_message = "continue keeps the error as the result."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.work.Branches[0].States["work/crawl"].Items) == jsonencode([1, 2]) && jsondecode(local.definition).States.work.Branches[0].States["work/crawl"].ItemProcessor.States["work/crawl run"].Type == "Parallel" && jsondecode(local.definition).States.work.Branches[0].States["work/crawl"].ItemProcessor.States["work/crawl run"].Retry[0].MaxAttempts == 1
    error_message = "A watched step can repeat as a whole."
  }

  assert {
    condition     = jsondecode(local.definition).States.work.Branches[2].StartAt == "work/maybe when" && jsonencode(jsondecode(local.definition).States.work.Branches[2].States["work/maybe when"]) == jsonencode({ Choices = [{ Condition = "{% $input.full = true %}", Next = "work/maybe" }], Default = "work/maybe skipped", Type = "Choice" }) && jsonencode(jsondecode(local.definition).States.work.Branches[2].States["work/maybe skipped"]) == jsonencode({ End = true, Output = { maybe = { skipped = true } }, Type = "Pass" }) && jsondecode(local.definition).States.work.Branches[2].States["work/maybe"].TimeoutSeconds == 300
    error_message = "A condition can skip a step."
  }

  assert {
    condition     = !contains(keys(local.policy_statements), "LookForOlderRuns")
    error_message = "No look, no right."
  }
}

run "skip" {
  command   = apply
  state_key = "all"

  variables {
    overlap = "skip"
  }

  assert {
    condition     = jsondecode(local.definition).States["Is an older run working"].Choices[1].Condition == "{% $states.input.listed %}" && jsondecode(local.definition).States["Is an older run working"].Choices[1].Next == "Skipped" && jsonencode(jsondecode(local.definition).States.Skipped) == jsonencode({ Output = { skipped = true }, Type = "Succeed" })
    error_message = "With skip a new run ends at once."
  }
}

run "triggers" {
  command   = apply
  state_key = "all"

  variables {
    triggers = {
      nightly = { schedule = { expression = "cron(0 2 * * ? *)", timezone = "Europe/Berlin", flexible_window_minutes = 15 }, input = jsonencode({ full = true }) }
      hourly  = { schedule = { expression = "rate(1 hour)" }, enabled = false }
      files   = { s3 = { bucket = "shop-files", prefix = "landing/", suffix = ".csv" } }
      any     = { s3 = { bucket = "shop-files" } }
      paid    = { event = { pattern = jsonencode({ source = ["shop.orders"] }) }, enabled = false, input = jsonencode({ a = 1 }) }
      upper   = { pipeline = { arn = "arn:aws:states:eu-west-1:111122223333:stateMachine:other", statuses = ["SUCCEEDED", "FAILED"] } }
      inbox   = { queue = { arn = "arn:aws:sqs:eu-west-1:111122223333:inbox", batch_size = 5, filters = [jsonencode({ body = { a = [1] } })], kms_key = { arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" } } }
      changes = { stream = { arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/orders/stream/2026-01-01T00:00:00.000" }, enabled = false }
    }

    alarms         = { create = true, sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:data" }
    execution_logs = { create = true }
    alerts         = { team = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:data" } }

    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    managed_policy_arns      = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
  }

  assert {
    condition     = jsonencode(sort(keys(module.schedules[0].schedule_arns))) == jsonencode(["hourly", "nightly"]) && jsonencode(sort(keys(module.rules[0].arns))) == jsonencode(["any", "files", "paid", "upper"]) && jsonencode(sort(keys(module.pipes))) == jsonencode(["changes", "inbox"])
    error_message = "Each trigger is made by its module."
  }

  assert {
    condition     = jsonencode(local.patterns.files) == jsonencode({ detail = { bucket = { name = ["shop-files"] }, object = { key = [{ wildcard = "landing/*.csv" }] } }, "detail-type" = ["Object Created"], source = ["aws.s3"] }) && jsonencode(local.patterns.any.detail) == jsonencode({ bucket = { name = ["shop-files"] } }) && jsonencode(local.patterns.upper.detail) == jsonencode({ stateMachineArn = ["arn:aws:states:eu-west-1:111122223333:stateMachine:other"], status = ["FAILED", "SUCCEEDED"] }) && jsonencode(local.patterns.paid) == jsonencode({ source = ["shop.orders"] })
    error_message = "The patterns must fit the events of AWS."
  }

  assert {
    condition     = jsonencode(local.pipes.inbox) == jsonencode({ arn = "arn:aws:sqs:eu-west-1:111122223333:inbox", batch_size = 5, filters = ["{\"body\":{\"a\":[1]}}"], keys = { source = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f" }, paused = false, stream = null }) && !local.rules.paid.enabled && local.rules.files.enabled && local.rules.paid.targets.pipeline.input == "{\"a\":1}" && local.pipes.changes.paused && local.pipes.changes.stream.starting_position == "LATEST" && local.pipes.changes.batch_size == 100
    error_message = "Queues and streams go through a pipe."
  }

  assert {
    condition     = jsonencode(sort(keys(output.alarm_arns))) == jsonencode(["failed", "throttled", "timed_out"]) && length(module.schedules[0].alarm_arns) > 0 && length(module.rules[0].alarm_arns) > 0 && length(module.pipes["inbox"].alarm_arns) > 0
    error_message = "A start that fails must be noticed too."
  }
}

run "back_to_defaults" {
  command   = apply
  state_key = "all"

  assert {
    condition     = jsondecode(local.definition).QueryLanguage == "JSONata" && jsondecode(local.definition).TimeoutSeconds == 86400 && jsondecode(local.definition).StartAt == "Start" && jsonencode(sort(keys(jsondecode(local.definition).States))) == jsonencode(["Done", "Failed", "Is an older run working", "Look for older runs", "Start", "Wait for older runs", "clean", "extract"])
    error_message = "Two stages, the look for older runs, and the two ends."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.Start.Assign) == jsonencode({ input = "{% $states.input %}", results = {} }) && jsondecode(local.definition).States.Start.Next == "Look for older runs" && jsondecode(local.definition).States["Is an older run working"].Choices[0].Next == "extract" && jsondecode(local.definition).States["Is an older run working"].Default == "Wait for older runs" && jsondecode(local.definition).States["Wait for older runs"].Next == "Look for older runs"
    error_message = "A new run waits for older ones."
  }

  assert {
    condition     = length(setsubtract(flatten([for state in values(jsondecode(local.definition).States) : concat([for next in [try(state.Next, null), try(state.Default, null)] : next if next != null], [for choice in try(state.Choices, []) : choice.Next], [for catch in try(state.Catch, []) : catch.Next])]), keys(jsondecode(local.definition).States))) == 0
    error_message = "Every state that is named must exist."
  }

  assert {
    condition     = jsondecode(local.definition).States.extract.Type == "Parallel" && jsondecode(local.definition).States.extract.Next == "clean" && jsondecode(local.definition).States.clean.Next == "Done" && length(jsondecode(local.definition).States.extract.Branches) == 1 && jsondecode(local.definition).States.extract.Assign.results == "{% $merge([$results, {'extract': $merge($states.result)}]) %}"
    error_message = "The next stage waits for all steps, and results are kept."
  }

  assert {
    condition     = jsondecode(local.definition).States.extract.Catch[0].Next == "Failed" && jsonencode(jsondecode(local.definition).States.extract.Catch[0].ErrorEquals) == jsonencode(["States.ALL"]) && strcontains(jsondecode(local.definition).States.extract.Catch[0].Assign.error, "'stage': 'extract'") && jsondecode(local.definition).States.Failed.Type == "Fail"
    error_message = "A failed stage ends the run."
  }

  assert {
    condition     = jsonencode(jsondecode(local.definition).States.extract.Branches[0]) == jsonencode({ StartAt = "extract/scrape", States = { "extract/scrape" = { Arguments = { FunctionName = "arn:aws:lambda:eu-west-1:111122223333:function:scrape:live", Payload = { input = "{% $input %}", results = "{% $results %}" } }, End = true, Output = { scrape = "{% $exists($states.result.Payload) ? $states.result.Payload : {} %}" }, Resource = "arn:aws:states:::lambda:invoke", Retry = [{ BackoffRate = 2, ErrorEquals = ["Lambda.AWSLambdaException", "Lambda.ClientExecutionTimeoutException", "Lambda.SdkClientException", "Lambda.ServiceException", "Lambda.TooManyRequestsException"], IntervalSeconds = 30, JitterStrategy = "FULL", MaxAttempts = 5, MaxDelaySeconds = 300 }], TimeoutSeconds = 7200, Type = "Task" } } })
    error_message = "A Lambda step is one task."
  }

  assert {
    condition     = jsondecode(local.definition).States.clean.Branches[0].States["clean/orders"].Resource == "arn:aws:states:::glue:startJobRun.sync" && jsonencode(jsondecode(local.definition).States.clean.Branches[0].States["clean/orders"].Arguments) == jsonencode({ Arguments = {}, JobName = "shop-dev-orders" })
    error_message = "A Glue step waits for the job."
  }

  assert {
    condition     = jsonencode(local.access.functions) == jsonencode(["arn:aws:lambda:eu-west-1:111122223333:function:scrape:live"]) && jsonencode(keys(local.policy_statements)) == jsonencode(["LookForOlderRuns", "RunGlueJobs"]) && jsonencode(local.policy_statements.RunGlueJobs.resources) == jsonencode(["arn:aws:glue:eu-west-1:111122223333:job/shop-dev-orders"]) && jsonencode(local.policy_statements.LookForOlderRuns.resources) == jsonencode(["arn:aws:states:eu-west-1:111122223333:stateMachine:shop-dev-orders"])
    error_message = "The role may use only what the steps name."
  }

  assert {
    condition     = length(module.schedules) + length(module.rules) + length(module.pipes) + length(module.query) + length(aws_iam_policy.athena) + length(output.alarm_arns) == 0 && output.query_workgroup_name == null && output.query_user_policy_json == null && output.approver_policy_json == null
    error_message = "Everything else is off."
  }

  assert {
    condition     = output.arn == "arn:aws:states:eu-west-1:111122223333:stateMachine:shop-dev-orders" && output.id == output.arn && output.role_arn == "arn:aws:iam::111122223333:role/mocked" && strcontains(output.start_policy_json, "states:StartExecution")
    error_message = "The outputs must be there."
  }
}

run "own_role" {
  command   = apply
  state_key = "own"

  variables {
    role = { arn = "arn:aws:iam::111122223333:role/own" }

    query  = { create = true }
    stages = [{ name = "a", steps = { b = { athena = { query = "SELECT 1", database = "x" } }, c = { sns = { topic_arn = "arn:aws:sns:eu-west-1:111122223333:data", message = "x" } } } }]
  }

  assert {
    condition     = output.role_arn == "arn:aws:iam::111122223333:role/own" && length(local.policy_statements) + length(aws_iam_policy.athena) + length(local.access.topics) == 0 && local.query_encryption == "customer_key"
    error_message = "With an own role the module writes no rights."
  }
}

run "aws_key" {
  command   = apply
  state_key = "awskey"

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    query       = { create = true, access = { buckets = { files = { arn = "arn:aws:s3:::shop-files" } } } }
    triggers    = { nightly = { schedule = { expression = "rate(1 day)" } } }
  }

  assert {
    condition     = local.query_encryption == "aws_key" && output.query_workgroup_name == "shop-dev-orders"
    error_message = "The AWS key works everywhere."
  }
}

run "nulls_are_defaults" {
  command   = apply
  state_key = "nulls"

  variables {
    overlap         = null
    timeout_minutes = null
    workgroups      = null
    kms_key_arns    = null
    query           = { create = null, encryption = null, max_scan_gb = null, saved_queries = null, access = null, results = null }
    triggers        = { nightly = { schedule = { expression = "rate(1 day)", timezone = null, flexible_window_minutes = null }, input = null, enabled = null } }
    stages          = [{ name = "a", run_on = null, steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f", payload = null }, when = null, for_each = null, output = null, retries = null, retry_wait_seconds = null, timeout_minutes = null, on_failure = null } } }]
  }

  assert {
    condition     = jsondecode(local.definition).TimeoutSeconds == 86400 && length(module.query) == 0 && length(jsondecode(local.definition).States.a.Branches[0].States["a/b"].Retry) == 1
    error_message = "Null must be the same as not set."
  }
}

run "china" {
  command = plan

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_data {
    target = module.workflow.data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_data {
    target = module.workflow.data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
    role        = { arn = "arn:aws-cn:iam::111122223333:role/own" }
    stages      = [{ name = "a", steps = { b = { sqs = { queue_arn = "arn:aws-cn:sqs:cn-north-1:111122223333:q", message = "x" } } } }]
  }

  assert {
    condition     = jsondecode(local.definition).States.a.Branches[0].States["a/b"].Arguments.QueueUrl == "https://sqs.cn-north-1.amazonaws.com.cn/111122223333/q" && jsondecode(local.definition).States.a.Branches[0].States["a/b"].Resource == "arn:aws-cn:states:::sqs:sendMessage"
    error_message = "ARNs must have the right partition."
  }
}

run "application_fails" {
  command = plan

  variables {
    application = "A b"
  }

  expect_failures = [var.application]
}

run "environment_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "name_characters_fails" {
  command = plan

  variables {
    name = "a b"
  }

  expect_failures = [var.name]
}

run "name_length_fails" {
  command = plan

  variables {
    name = join("", [for index in range(40) : "a"])
  }

  expect_failures = [var.name]
}

run "tags_count_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "k${index}" => "v" }
  }

  expect_failures = [var.tags]
}

run "tags_characters_fails" {
  command = plan

  variables {
    tags = { "a!" = "v" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_fails" {
  command = plan

  variables {
    tags = { "aws:x" = "v" }
  }

  expect_failures = [var.tags]
}

run "stages_empty_fails" {
  command = plan

  variables {
    stages = []
  }

  expect_failures = [var.stages]
}

run "stages_only_failure_fails" {
  command = plan

  variables {
    stages = [{ name = "a", run_on = "failure", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" } } } }]
  }

  expect_failures = [var.stages]
}

run "stages_run_on_fails" {
  command = plan

  variables {
    stages = [{ name = "z", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" } } } }, { name = "a", run_on = "x", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" } } } }]
  }

  expect_failures = [var.stages]
}

run "stages_no_steps_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = {} }]
  }

  expect_failures = [var.stages]
}

run "stages_same_name_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" } } } }, { name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" } } } }]
  }

  expect_failures = [var.stages]
}

run "stages_name_fails" {
  command = plan

  variables {
    stages = [{ name = "a-b", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" } } } }]
  }

  expect_failures = [var.stages]
}

run "stages_order_fails" {
  command = plan

  variables {
    stages = [{ name = "z", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" } } } }, { name = "f", run_on = "failure", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" } } } }, { name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_no_kind_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { retries = 1 } } }]
  }

  expect_failures = [var.stages]
}

run "step_two_kinds_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" }, wait = { seconds = 1 } } } }]
  }

  expect_failures = [var.stages]
}

run "step_on_failure_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" }, on_failure = "x" } } }]
  }

  expect_failures = [var.stages]
}

run "step_retries_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" }, retries = 100 } } }]
  }

  expect_failures = [var.stages]
}

run "step_timeout_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" }, timeout_minutes = 0 } } }]
  }

  expect_failures = [var.stages]
}

run "step_when_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" }, when = "$input.x" } } }]
  }

  expect_failures = [var.stages]
}

run "step_items_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" }, for_each = { items = "a" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_parallel_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f" }, for_each = { items = "[]", max_parallel = 41 } } } }]
  }

  expect_failures = [var.stages]
}

run "step_payload_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:f", payload = "x" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_wait_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { wait = { seconds = 0 } } } }]
  }

  expect_failures = [var.stages]
}

run "step_wait_retries_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { wait = { seconds = 1 }, retries = 1 } } }]
  }

  expect_failures = [var.stages]
}

run "step_lambda_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { lambda = { arn = "f" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_glue_name_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { glue_job = { name = "arn:aws:glue:x" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_glue_arguments_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { glue_job = { name = "x", arguments = { day = "1" } } } } }]
  }

  expect_failures = [var.stages]
}

run "step_athena_both_fails" {
  command = plan

  variables {
    workgroups = { t = { name = "t", policy_json = jsonencode({ Statement = [] }) } }
    stages     = [{ name = "a", steps = { b = { athena = { workgroup = "t" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_athena_saved_fails" {
  command = plan

  variables {
    query  = { create = true }
    stages = [{ name = "a", steps = { b = { athena = { saved_query = "x" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_athena_no_workgroup_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { athena = { query = "SELECT 1" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_athena_workgroup_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { athena = { query = "SELECT 1", workgroup = "x" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_athena_key_fails" {
  command = plan

  variables {
    query  = { create = true, access = { table_buckets = { a = { arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/lake" } } } }
    stages = [{ name = "a", steps = { b = { athena = { query = "SELECT 1" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_redshift_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { redshift = { sql = "x", database = "d" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_batch_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { batch = { job_queue_arn = "q", job_definition_arn = "d" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_ecs_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { ecs = { cluster_arn = "c", task_definition_arn = "t", subnet_ids = ["s"], security_group_ids = ["g"], command = ["x"] } } } }]
  }

  expect_failures = [var.stages]
}

run "step_pipeline_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { pipeline = { arn = "x" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_http_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { http = { url = "http://x/", connection_arn = "c" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_topic_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { sns = { topic_arn = "x", message = "x" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_fifo_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { sqs = { queue_arn = "arn:aws:sqs:eu-west-1:111122223333:q.fifo", message = "x" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_event_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { event = { bus_arn = "arn:aws:events:eu-west-1:111122223333:event-bus/x", source = "aws.x", detail_type = "x" } } } }]
  }

  expect_failures = [var.stages]
}

run "step_api_fails" {
  command = plan

  variables {
    stages = [{ name = "a", steps = { b = { aws_api = { service = "s3", action = "GetObject", statements = {} } } } }]
  }

  expect_failures = [var.stages]
}

run "triggers_none_fails" {
  command = plan

  variables {
    triggers = { a = {} }
  }

  expect_failures = [var.triggers]
}

run "triggers_label_fails" {
  command = plan

  variables {
    triggers = { A = { schedule = { expression = "rate(1 day)" } } }
  }

  expect_failures = [var.triggers]
}

run "triggers_input_fails" {
  command = plan

  variables {
    triggers = { a = { schedule = { expression = "rate(1 day)" }, input = "x" } }
  }

  expect_failures = [var.triggers]
}

run "triggers_queue_input_fails" {
  command = plan

  variables {
    triggers = { a = { queue = { arn = "arn:aws:sqs:eu-west-1:111122223333:q" }, input = "{}" } }
  }

  expect_failures = [var.triggers]
}

run "triggers_s3_fails" {
  command = plan

  variables {
    triggers = { a = { s3 = { bucket = "arn:aws:s3:::x" } } }
  }

  expect_failures = [var.triggers]
}

run "triggers_s3_star_fails" {
  command = plan

  variables {
    triggers = { a = { s3 = { bucket = "xxx", prefix = "a*" } } }
  }

  expect_failures = [var.triggers]
}

run "triggers_pattern_fails" {
  command = plan

  variables {
    triggers = { a = { event = { pattern = "x" } } }
  }

  expect_failures = [var.triggers]
}

run "triggers_pipeline_fails" {
  command = plan

  variables {
    triggers = { a = { pipeline = { arn = "arn:aws:states:eu-west-1:111122223333:stateMachine:x", statuses = ["RUNNING"] } } }
  }

  expect_failures = [var.triggers]
}

run "triggers_stream_fails" {
  command = plan

  variables {
    triggers = { a = { stream = { arn = "x" } } }
  }

  expect_failures = [var.triggers]
}

run "overlap_fails" {
  command = plan

  variables {
    overlap = "x"
  }

  expect_failures = [var.overlap]
}

run "timeout_minutes_fails" {
  command = plan

  variables {
    timeout_minutes = 0
  }

  expect_failures = [var.timeout_minutes]
}

run "workgroups_fails" {
  command = plan

  variables {
    workgroups = { query = { name = "x", policy_json = "{}" } }
  }

  expect_failures = [var.workgroups]
}

run "query_encryption_fails" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    query       = { create = true, encryption = "customer_key" }
  }

  expect_failures = [var.query]
}

run "query_off_fails" {
  command = plan

  variables {
    query = { saved_queries = { a = { database = "x", query = "SELECT 1" } } }
  }

  expect_failures = [var.query]
}

run "encryption_fails" {
  command = plan

  variables {
    encryption = "none"
  }

  expect_failures = [var.encryption]
}

run "kms_key_arn_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_missing_fails" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_arns_fails" {
  command = plan

  variables {
    kms_key_arns = ["alias/x"]
  }

  expect_failures = [var.kms_key_arns]
}

run "role_fails" {
  command = plan

  variables {
    role = { arn = "x" }
  }

  expect_failures = [var.role]
}

run "managed_policy_arns_fails" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "permissions_boundary_arn_fails" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "execution_logs_level_fails" {
  command = plan

  variables {
    execution_logs = { level = "x" }
  }

  expect_failures = [var.execution_logs]
}

run "execution_logs_days_fails" {
  command = plan

  variables {
    execution_logs = { retention_in_days = 2 }
  }

  expect_failures = [var.execution_logs]
}

run "alarms_topic_fails" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "alarms_key_fails" {
  command = plan

  variables {
    alarms = { disabled = ["x"] }
  }

  expect_failures = [var.alarms]
}

run "alerts_label_fails" {
  command = plan

  variables {
    alerts = { A = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:data" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_topic_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "x" } }
  }

  expect_failures = [var.alerts]
}

run "alerts_events_fails" {
  command = plan

  variables {
    alerts = { a = { sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:data", events = [] } }
  }

  expect_failures = [var.alerts]
}
