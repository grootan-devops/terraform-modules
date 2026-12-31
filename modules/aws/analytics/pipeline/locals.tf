locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region
  account_id    = data.aws_caller_identity.current.account_id
  state_machine = "arn:${local.partition}:states:${local.region}:${local.account_id}:stateMachine:${local.rendered_name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  kinds = ["lambda", "glue_job", "glue_crawler", "athena", "redshift", "batch", "ecs", "pipeline", "http", "sns", "sqs", "event", "approval", "wait", "aws_api"]

  steps = merge([
    for stage in var.stages : {
      for label, step in stage.steps : "${stage.name}/${label}" => merge(step, {
        label   = label
        kind    = try([for kind in local.kinds : kind if step[kind] != null][0], "none")
        sid     = replace(title(replace("${stage.name} ${label}", "_", " ")), " ", "")
        seconds = 60 * coalesce(step.timeout_minutes, step.approval != null || step.pipeline != null ? 1440 : 120)
      })
    }
  ]...)

  by_kind = { for kind in local.kinds : kind => { for key, step in local.steps : key => step if step.kind == kind } }

  athena_workgroups = merge(
    { for label, workgroup in var.workgroups : label => workgroup.name },
    { for label in ["query"] : label => module.query[0].name if var.query.create },
  )

  used_workgroups = distinct([for step in values(local.by_kind.athena) : coalesce(step.athena.workgroup, "query")])

  query_encryption = coalesce(var.query.encryption, var.encryption)
}
