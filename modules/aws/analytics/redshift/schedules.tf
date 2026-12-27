module "schedule_role" {
  source = "../../security/iam/role"
  count  = length(local.cluster.schedules) > 0 ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-redshift-schedules-${terraform_data.region.output}"
  description              = "Pauses and resumes the Redshift cluster ${local.warehouse_name}."
  tags                     = var.tags
  trusted_services         = ["scheduler.redshift.amazonaws.com"]
  managed_policy_arns      = local.cluster.schedule_role.managed_policy_arns
  permissions_boundary_arn = local.cluster.schedule_role.permissions_boundary_arn

  inline_policies = {
    pause-and-resume = {
      statements = {
        PauseAndResume = {
          actions   = ["redshift:PauseCluster", "redshift:ResumeCluster"]
          resources = [aws_redshift_cluster.this[0].arn]
        }
      }
    }
  }
}

resource "aws_redshift_scheduled_action" "this" {
  for_each = local.cluster.schedules

  name        = "${local.rendered_name}-redshift-${each.key}"
  description = "${title(each.value.action)}s the Redshift cluster ${local.warehouse_name}"
  schedule    = each.value.schedule
  enable      = each.value.enabled
  start_time  = each.value.start_time
  end_time    = each.value.end_time
  iam_role    = module.schedule_role[0].arn

  target_action {
    dynamic "pause_cluster" {
      for_each = each.value.action == "pause" ? [local.warehouse_name] : []

      content {
        cluster_identifier = pause_cluster.value
      }
    }

    dynamic "resume_cluster" {
      for_each = each.value.action == "resume" ? [local.warehouse_name] : []

      content {
        cluster_identifier = resume_cluster.value
      }
    }
  }

  depends_on = [aws_redshift_cluster.this, module.schedule_role]
}
