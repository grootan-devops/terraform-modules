resource "aws_batch_job_definition" "this" {
  for_each = var.job_definitions

  name                       = "${local.rendered_name}-${each.key}"
  type                       = each.value.nodes > 1 ? "multinode" : "container"
  platform_capabilities      = each.value.runs_on == "eks" ? null : [upper(each.value.runs_on)]
  container_properties       = local.shapes[each.key] == "container" ? jsonencode(merge(local.containers[each.key][0], local.tasks[each.key], { jobRoleArn = local.job_role_arns[each.key] })) : null
  ecs_properties             = local.shapes[each.key] == "ecs" ? jsonencode({ taskProperties = [merge(local.tasks[each.key], { taskRoleArn = local.job_role_arns[each.key], containers = local.named_containers[each.key] })] }) : null
  node_properties            = local.shapes[each.key] == "nodes" ? jsonencode({ mainNode = 0, numNodes = each.value.nodes, nodeRangeProperties = [{ targetNodes = "0:${each.value.nodes - 1}", container = merge(local.containers[each.key][0], local.tasks[each.key], { jobRoleArn = local.job_role_arns[each.key] }) }] }) : null
  parameters                 = length(each.value.parameters) > 0 ? each.value.parameters : null
  scheduling_priority        = each.value.scheduling_priority
  propagate_tags             = each.value.runs_on == "eks" ? null : true
  deregister_on_new_revision = !each.value.keep_old_revisions
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  retry_strategy {
    attempts = each.value.attempts

    dynamic "evaluate_on_exit" {
      for_each = each.value.retry_rules

      content {
        action           = upper(evaluate_on_exit.value.action)
        on_exit_code     = evaluate_on_exit.value.exit_code
        on_reason        = evaluate_on_exit.value.reason
        on_status_reason = evaluate_on_exit.value.status_reason
      }
    }
  }

  dynamic "timeout" {
    for_each = each.value.timeout_seconds == 0 ? [] : [each.value.timeout_seconds]

    content {
      attempt_duration_seconds = timeout.value
    }
  }

  dynamic "eks_properties" {
    for_each = each.value.runs_on == "eks" ? [each.value] : []

    content {
      pod_properties {
        host_network         = false
        dns_policy           = "ClusterFirst"
        service_account_name = eks_properties.value.service_account

        containers {
          name              = "main"
          image             = eks_properties.value.image
          image_pull_policy = "IfNotPresent"
          args              = eks_properties.value.command

          dynamic "env" {
            for_each = eks_properties.value.environment

            content {
              name  = env.key
              value = env.value
            }
          }

          resources {
            limits = merge(
              { cpu = tostring(local.job_sizes[each.key].vcpus), memory = "${local.job_sizes[each.key].memory_mib}Mi" },
              eks_properties.value.gpus > 0 ? { "nvidia.com/gpu" = tostring(eks_properties.value.gpus) } : {},
            )
          }

          security_context {
            allow_privilege_escalation = false
            privileged                 = false
            read_only_root_file_system = eks_properties.value.readonly_root_filesystem
            run_as_user                = eks_properties.value.user == null ? null : tonumber(split(":", eks_properties.value.user)[0])
            run_as_group               = eks_properties.value.user == null ? null : try(tonumber(split(":", eks_properties.value.user)[1]), null)
            run_as_non_root            = eks_properties.value.run_as_non_root ? true : null
          }

          dynamic "volume_mounts" {
            for_each = eks_properties.value.volumes

            content {
              name       = volume_mounts.key
              mount_path = volume_mounts.value.path
              read_only  = volume_mounts.value.read_only
            }
          }
        }

        metadata {
          labels = { app = "${var.name}-${each.key}" }
        }

        dynamic "volumes" {
          for_each = eks_properties.value.volumes

          content {
            name = volumes.key

            empty_dir {
              medium     = volumes.value.in_memory ? "Memory" : null
              size_limit = "${volumes.value.size_gib}Gi"
            }
          }
        }
      }
    }
  }

  depends_on = [module.log_group, module.execution_role, module.job_role]
}
