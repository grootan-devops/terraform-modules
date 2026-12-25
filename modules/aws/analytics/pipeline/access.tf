locals {
  own_role = var.role == null
  allowed  = { for kind, steps in local.by_kind : kind => { for key, step in steps : key => step if local.own_role } }

  access = {
    functions      = [for step in values(local.allowed.lambda) : step.lambda.arn]
    state_machines = [for step in values(local.allowed.pipeline) : step.pipeline.arn]
    queues         = [for step in values(local.allowed.sqs) : step.sqs.queue_arn]
    topics         = concat([for step in values(local.allowed.sns) : step.sns.topic_arn], [for step in values(local.allowed.approval) : step.approval.topic_arn])
    event_buses    = [for step in values(local.allowed.event) : step.event.bus_arn]
    ecs_tasks      = [for step in values(local.allowed.ecs) : { cluster_arn = step.ecs.cluster_arn, task_definition_arn = step.ecs.task_definition_arn, role_arns = step.ecs.role_arns }]
    http_endpoints = { for step in values(local.allowed.http) : step.sid => { url = coalesce(step.http.allowed_url, step.http.url), connection_arn = step.http.connection_arn, methods = [step.http.method] } }
    kms_keys       = [for arn in var.kms_key_arns : arn if local.own_role]
  }

  glue_arn     = "arn:${local.partition}:glue:${local.region}:${local.account_id}"
  batch_arn    = "arn:${local.partition}:batch:${local.region}:${local.account_id}"
  redshift_dbs = { for key, step in local.allowed.redshift : key => step.redshift if step.redshift.secret_arn == null }

  policy_statements = merge(
    { for sid in ["LookForOlderRuns"] : sid => {
      actions   = ["states:ListExecutions"]
      resources = [local.state_machine]
    } if local.own_role && var.overlap != "allow" },

    { for steps in [values(local.allowed.glue_job)] : "RunGlueJobs" => {
      actions   = ["glue:BatchStopJobRun", "glue:GetJobRun", "glue:GetJobRuns", "glue:StartJobRun"]
      resources = distinct([for step in steps : "${local.glue_arn}:job/${step.glue_job.name}"])
    } if length(steps) > 0 },

    { for steps in [values(local.allowed.glue_crawler)] : "RunGlueCrawlers" => {
      actions   = ["glue:GetCrawler", "glue:StartCrawler"]
      resources = distinct([for step in steps : "${local.glue_arn}:crawler/${step.glue_crawler.name}"])
    } if length(steps) > 0 },

    { for steps in [values(local.allowed.batch)] : "SubmitBatchJobs" => {
      actions   = ["batch:SubmitJob"]
      resources = distinct(flatten([for step in steps : [step.batch.job_queue_arn, can(regex(":[0-9]+$", step.batch.job_definition_arn)) ? step.batch.job_definition_arn : "${step.batch.job_definition_arn}:*", "${local.batch_arn}:job/${local.rendered_name}-*"]]))
    } if length(steps) > 0 },

    { for steps in [values(local.allowed.batch)] : "StopBatchJobs" => {
      actions   = ["batch:TerminateJob"]
      resources = ["${local.batch_arn}:job/*"]
    } if length(steps) > 0 },

    { for steps in [values(local.allowed.batch)] : "LookAtBatchJobs" => {
      actions   = ["batch:DescribeJobs"]
      resources = ["*"]
    } if length(steps) > 0 },

    { for steps in [values(local.allowed.batch)] : "WaitForBatchJobs" => {
      actions   = ["events:DescribeRule", "events:PutRule", "events:PutTargets"]
      resources = ["arn:${local.partition}:events:${local.region}:${local.account_id}:rule/StepFunctionsGetEventsForBatchJobsRule"]
    } if length(steps) > 0 },

    { for steps in [values(local.allowed.redshift)] : "RunRedshiftSql" => {
      actions   = ["redshift-data:ExecuteStatement"]
      resources = distinct([for step in steps : try(step.redshift.workgroup.arn, step.redshift.cluster.arn)])
    } if length(steps) > 0 },

    { for steps in [values(local.allowed.redshift)] : "LookAtRedshiftSql" => {
      actions    = ["redshift-data:DescribeStatement"]
      resources  = ["*"]
      conditions = [{ test = "StringEquals", variable = "redshift-data:statement-owner-iam-userid", values = ["$${aws:userid}"] }]
    } if length(steps) > 0 },

    { for arns in [[for database in values(local.redshift_dbs) : database.workgroup.arn if database.workgroup != null]] : "LoginToRedshiftServerless" => {
      actions   = ["redshift-serverless:GetCredentials"]
      resources = distinct(arns)
    } if length(arns) > 0 },

    { for arns in [[for database in values(local.redshift_dbs) : "${replace(database.cluster.arn, ":cluster:", ":dbname:")}/${database.database}" if database.cluster != null]] : "LoginToRedshiftCluster" => {
      actions   = ["redshift:GetClusterCredentialsWithIAM"]
      resources = distinct(arns)
    } if length(arns) > 0 },

    { for arns in [[for step in values(local.allowed.redshift) : step.redshift.secret_arn if step.redshift.secret_arn != null]] : "ReadRedshiftSecrets" => {
      actions   = ["secretsmanager:GetSecretValue"]
      resources = distinct(arns)
    } if length(arns) > 0 },

    merge([for step in values(local.allowed.aws_api) : { for sid, statement in step.aws_api.statements : "${step.sid}${sid}" => statement }]...),
  )
}

resource "aws_iam_policy" "athena" {
  for_each = toset(local.own_role ? local.used_workgroups : [])

  name        = "${local.rendered_name}-pipeline-athena-${each.key}-${terraform_data.region.output}"
  description = "Lets the pipeline ${local.rendered_name} run queries in the Athena workgroup ${each.key}."
  policy      = each.key == "query" ? module.query[0].writer_policy_json : var.workgroups[each.key].policy_json
  tags        = merge(local.tags, { Name = "${local.rendered_name}-pipeline-athena-${each.key}" })
}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}
