resource "aws_glue_job" "this" {
  for_each = var.jobs

  name              = local.job_names[each.key]
  role_arn          = var.service_role_arn
  glue_version      = each.value.glue_version
  worker_type       = each.value.worker_type
  number_of_workers = each.value.number_of_workers
  timeout           = each.value.timeout_minutes
  max_retries       = each.value.max_retries
  execution_class   = each.value.execution_class
  default_arguments = each.value.default_arguments
  connections       = [for connection in each.value.connections : lookup(local.connection_names, connection, connection)]

  security_configuration = aws_glue_security_configuration.this.name

  command {
    name            = each.value.command_name
    script_location = each.value.script_location
  }

  execution_property {
    max_concurrent_runs = each.value.max_concurrent_runs
  }

  lifecycle {
    precondition {
      condition     = alltrue([for connection in each.value.connections : contains(keys(var.connections), connection)])
      error_message = "Job ${each.key} lists connections ${jsonencode(each.value.connections)}. Each must be a key of the connections input. Allowed: ${jsonencode(keys(var.connections))}."
    }
  }

  tags = merge(local.tags, { Name = local.job_names[each.key] })
}
