resource "aws_arcregionswitch_plan" "this" {
  for_each = var.region_switch_plans

  name                            = coalesce(each.value.plan_name, "${local.rendered_name}-${each.key}")
  description                     = each.value.description
  execution_role                  = local.role_arns[each.key]
  recovery_approach               = each.value.recovery_approach
  regions                         = each.value.regions
  primary_region                  = each.value.primary_region
  recovery_time_objective_minutes = each.value.recovery_time_minutes
  service_quota_checks_enabled    = each.value.quota_checks != "off"
  tags                            = merge(local.tags, { Name = coalesce(each.value.plan_name, "${local.rendered_name}-${each.key}") })

  dynamic "associated_alarms" {
    for_each = each.value.alarms

    content {
      map_block_key       = associated_alarms.key
      alarm_type          = associated_alarms.value.type
      resource_identifier = associated_alarms.value.arn
      cross_account_role  = associated_alarms.value.cross_account_role
      external_id         = associated_alarms.value.external_id
    }
  }

  dynamic "triggers" {
    for_each = each.value.triggers

    content {
      action                               = triggers.value.action
      description                          = coalesce(triggers.value.description, triggers.key)
      target_region                        = triggers.value.target_region
      min_delay_minutes_between_executions = triggers.value.minimum_delay_minutes

      dynamic "conditions" {
        for_each = triggers.value.conditions

        content {
          associated_alarm_name = conditions.key
          condition             = conditions.value
        }
      }
    }
  }

  dynamic "report_configuration" {
    for_each = each.value.report[*]

    content {
      report_output {
        s3_configuration {
          bucket_path  = "s3://${report_configuration.value.bucket_name}${report_configuration.value.prefix == null ? "" : "/${report_configuration.value.prefix}"}"
          bucket_owner = coalesce(report_configuration.value.bucket_owner, data.aws_caller_identity.current.account_id)
        }
      }
    }
  }

  dynamic "workflow" {
    for_each = each.value.workflows

    content {
      workflow_target_action = workflow.value.action
      workflow_target_region = workflow.value.region
      workflow_description   = coalesce(workflow.value.description, workflow.key)

      dynamic "step" {
        for_each = workflow.value.steps

        content {
          name                 = step.value.name
          description          = step.value.description
          execution_block_type = local.step_types[one([for kind in keys(local.step_types) : kind if try(step.value[kind], null) != null])]

          dynamic "execution_approval_config" {
            for_each = step.value.approval[*]
            content {
              approval_role   = execution_approval_config.value.role_arn
              timeout_minutes = step.value.timeout_minutes

            }
          }
          dynamic "region_switch_plan_config" {
            for_each = step.value.plan[*]
            content {
              arn                = region_switch_plan_config.value.arn
              cross_account_role = region_switch_plan_config.value.cross_account_role
              external_id        = region_switch_plan_config.value.external_id

            }
          }
          dynamic "custom_action_lambda_config" {
            for_each = step.value.lambda[*]
            content {
              region_to_run          = custom_action_lambda_config.value.run_in
              retry_interval_minutes = custom_action_lambda_config.value.retry_minutes
              timeout_minutes        = step.value.timeout_minutes
              dynamic "lambda" {
                for_each = custom_action_lambda_config.value.functions
                content {
                  arn                = lambda.value.arn
                  payload            = lambda.value.payload
                  cross_account_role = lambda.value.cross_account_role
                  external_id        = lambda.value.external_id

                }
              }
              dynamic "ungraceful" {
                for_each = custom_action_lambda_config.value.skip_unplanned ? [true] : []
                content {
                  behavior = "skip"
                }
              }

            }
          }
          dynamic "lambda_event_source_mapping_config" {
            for_each = step.value.event_sources[*]
            content {
              action          = lambda_event_source_mapping_config.value.action
              timeout_minutes = step.value.timeout_minutes
              dynamic "region_event_source_mapping" {
                for_each = lambda_event_source_mapping_config.value.mappings
                content {
                  region             = region_event_source_mapping.key
                  arn                = region_event_source_mapping.value.arn
                  cross_account_role = region_event_source_mapping.value.cross_account_role
                  external_id        = region_event_source_mapping.value.external_id

                }
              }
              dynamic "ungraceful" {
                for_each = lambda_event_source_mapping_config.value.skip_unplanned ? [true] : []
                content {
                  behavior = "skip"
                }
              }

            }
          }
          dynamic "ec2_asg_capacity_increase_config" {
            for_each = step.value.auto_scaling[*]
            content {
              target_percent                = ec2_asg_capacity_increase_config.value.target_percent
              capacity_monitoring_approach  = ec2_asg_capacity_increase_config.value.capacity_from
              wait_elb_target_group_healthy = ec2_asg_capacity_increase_config.value.wait_for_healthy_targets ? "enabled" : "disabled"
              timeout_minutes               = step.value.timeout_minutes
              dynamic "asg" {
                for_each = ec2_asg_capacity_increase_config.value.groups
                content {
                  arn                = asg.value.arn
                  cross_account_role = asg.value.cross_account_role
                  external_id        = asg.value.external_id

                }
              }
              dynamic "ungraceful" {
                for_each = ec2_asg_capacity_increase_config.value.minimum_percent_unplanned[*]
                content {
                  minimum_success_percentage = ungraceful.value
                }
              }

            }
          }
          dynamic "ecs_capacity_increase_config" {
            for_each = step.value.ecs[*]
            content {
              target_percent                = ecs_capacity_increase_config.value.target_percent
              capacity_monitoring_approach  = ecs_capacity_increase_config.value.capacity_from
              wait_elb_target_group_healthy = ecs_capacity_increase_config.value.wait_for_healthy_targets ? "enabled" : "disabled"
              timeout_minutes               = step.value.timeout_minutes
              dynamic "service" {
                for_each = ecs_capacity_increase_config.value.services
                content {
                  cluster_arn        = service.value.cluster_arn
                  service_arn        = service.value.service_arn
                  cross_account_role = service.value.cross_account_role
                  external_id        = service.value.external_id

                }
              }
              dynamic "ungraceful" {
                for_each = ecs_capacity_increase_config.value.minimum_percent_unplanned[*]
                content {
                  minimum_success_percentage = ungraceful.value
                }
              }

            }
          }
          dynamic "eks_resource_scaling_config" {
            for_each = step.value.eks[*]
            content {
              target_percent               = eks_resource_scaling_config.value.target_percent
              capacity_monitoring_approach = eks_resource_scaling_config.value.capacity_from
              timeout_minutes              = step.value.timeout_minutes
              kubernetes_resource_type {
                api_version = eks_resource_scaling_config.value.api_version
                kind        = eks_resource_scaling_config.value.kind
              }
              dynamic "eks_clusters" {
                for_each = eks_resource_scaling_config.value.clusters
                content {
                  cluster_arn        = eks_clusters.value.arn
                  cross_account_role = eks_clusters.value.cross_account_role
                  external_id        = eks_clusters.value.external_id

                }
              }
              dynamic "scaling_resources" {
                for_each = eks_resource_scaling_config.value.workloads
                content {
                  namespace = scaling_resources.value.namespace
                  dynamic "resources" {
                    for_each = scaling_resources.value.regions
                    content {
                      resource_name = resources.key
                      name          = resources.value.name
                      namespace     = scaling_resources.value.namespace
                      hpa_name      = resources.value.hpa_name
                    }
                  }

                }
              }
              dynamic "ungraceful" {
                for_each = eks_resource_scaling_config.value.minimum_percent_unplanned[*]
                content {
                  minimum_success_percentage = ungraceful.value
                }
              }

            }
          }
          dynamic "global_aurora_config" {
            for_each = step.value.aurora_global[*]
            content {
              global_cluster_identifier = global_aurora_config.value.global_cluster_id
              database_cluster_arns     = values(global_aurora_config.value.cluster_arns)
              behavior                  = global_aurora_config.value.behavior
              timeout_minutes           = step.value.timeout_minutes
              cross_account_role        = global_aurora_config.value.cross_account_role
              external_id               = global_aurora_config.value.external_id
              dynamic "ungraceful" {
                for_each = global_aurora_config.value.failover_unplanned ? [true] : []
                content {
                  ungraceful = "failover"
                }
              }

            }
          }
          dynamic "document_db_config" {
            for_each = step.value.documentdb_global[*]
            content {
              global_cluster_identifier = document_db_config.value.global_cluster_id
              database_cluster_arns     = values(document_db_config.value.cluster_arns)
              behavior                  = document_db_config.value.behavior
              timeout_minutes           = step.value.timeout_minutes
              cross_account_role        = document_db_config.value.cross_account_role
              external_id               = document_db_config.value.external_id
              dynamic "ungraceful" {
                for_each = document_db_config.value.failover_unplanned ? [true] : []
                content {
                  ungraceful = "failover"
                }
              }

            }
          }
          dynamic "neptune_global_database_config" {
            for_each = step.value.neptune_global[*]
            content {
              global_cluster_identifier    = neptune_global_database_config.value.global_cluster_id
              region_database_cluster_arns = neptune_global_database_config.value.cluster_arns
              behavior                     = neptune_global_database_config.value.behavior
              timeout_minutes              = step.value.timeout_minutes
              cross_account_role           = neptune_global_database_config.value.cross_account_role
              external_id                  = neptune_global_database_config.value.external_id
              dynamic "ungraceful" {
                for_each = neptune_global_database_config.value.failover_unplanned ? [true] : []
                content {
                  ungraceful = "failover"
                }
              }

            }
          }
          dynamic "aurora_provisioned_scaling_config" {
            for_each = step.value.aurora_instance_scaling[*]
            content {
              global_cluster_identifier    = aurora_provisioned_scaling_config.value.global_cluster_id
              region_database_cluster_arns = aurora_provisioned_scaling_config.value.cluster_arns
              instance_arns                = aurora_provisioned_scaling_config.value.instance_arns
              timeout_minutes              = step.value.timeout_minutes
              cross_account_role           = aurora_provisioned_scaling_config.value.cross_account_role
              external_id                  = aurora_provisioned_scaling_config.value.external_id

            }
          }
          dynamic "aurora_serverless_scaling_config" {
            for_each = step.value.aurora_serverless_scaling[*]
            content {
              global_cluster_identifier    = aurora_serverless_scaling_config.value.global_cluster_id
              region_database_cluster_arns = aurora_serverless_scaling_config.value.cluster_arns
              target_percent               = aurora_serverless_scaling_config.value.target_percent
              timeout_minutes              = step.value.timeout_minutes
              cross_account_role           = aurora_serverless_scaling_config.value.cross_account_role
              external_id                  = aurora_serverless_scaling_config.value.external_id

            }
          }
          dynamic "rds_promote_read_replica_config" {
            for_each = step.value.rds_promote_replica[*]
            content {
              db_instance_arn_map = rds_promote_read_replica_config.value.instance_arns
              timeout_minutes     = step.value.timeout_minutes
              cross_account_role  = rds_promote_read_replica_config.value.cross_account_role
              external_id         = rds_promote_read_replica_config.value.external_id

            }
          }
          dynamic "rds_create_cross_region_read_replica_config" {
            for_each = step.value.rds_create_replica[*]
            content {
              db_instance_arn_map = rds_create_cross_region_read_replica_config.value.instance_arns
              timeout_minutes     = step.value.timeout_minutes
              cross_account_role  = rds_create_cross_region_read_replica_config.value.cross_account_role
              external_id         = rds_create_cross_region_read_replica_config.value.external_id

            }
          }
          dynamic "rds_switchover_read_replica_config" {
            for_each = step.value.rds_switchover_replica[*]
            content {
              db_instance_arn_map = rds_switchover_read_replica_config.value.instance_arns
              timeout_minutes     = step.value.timeout_minutes
              cross_account_role  = rds_switchover_read_replica_config.value.cross_account_role
              external_id         = rds_switchover_read_replica_config.value.external_id
              dynamic "ungraceful" {
                for_each = rds_switchover_read_replica_config.value.promote_unplanned ? [true] : []
                content {
                  ungraceful = "promoteReadReplica"
                }
              }

            }
          }
          dynamic "arc_routing_control_config" {
            for_each = step.value.routing_controls[*]
            content {
              timeout_minutes    = step.value.timeout_minutes
              cross_account_role = arc_routing_control_config.value.cross_account_role
              external_id        = arc_routing_control_config.value.external_id
              dynamic "region_and_routing_controls" {
                for_each = arc_routing_control_config.value.regions
                content {
                  region = region_and_routing_controls.key
                  dynamic "routing_control" {
                    for_each = region_and_routing_controls.value
                    content {
                      routing_control_arn = startswith(routing_control.key, "arn:") ? routing_control.key : local.routing_control_arns[routing_control.key]
                      state               = routing_control.value
                    }
                  }

                }
              }

            }
          }
          dynamic "route53_health_check_config" {
            for_each = step.value.health_check[*]
            content {
              hosted_zone_id     = route53_health_check_config.value.zone_id
              record_name        = route53_health_check_config.value.record_name
              timeout_minutes    = step.value.timeout_minutes
              cross_account_role = route53_health_check_config.value.cross_account_role
              external_id        = route53_health_check_config.value.external_id
              dynamic "record_set" {
                for_each = route53_health_check_config.value.record_sets
                content {
                  region                = record_set.key
                  record_set_identifier = record_set.value
                }
              }

            }
          }

          dynamic "parallel_config" {
            for_each = step.value.parallel == null ? [] : [step.value.parallel]

            content {
              dynamic "step" {
                for_each = parallel_config.value
                iterator = parallel_step

                content {
                  name                 = parallel_step.value.name
                  description          = parallel_step.value.description
                  execution_block_type = local.step_types[one([for kind in keys(local.step_types) : kind if try(parallel_step.value[kind], null) != null])]

                  dynamic "execution_approval_config" {
                    for_each = parallel_step.value.approval[*]
                    content {
                      approval_role   = execution_approval_config.value.role_arn
                      timeout_minutes = parallel_step.value.timeout_minutes

                    }
                  }
                  dynamic "region_switch_plan_config" {
                    for_each = parallel_step.value.plan[*]
                    content {
                      arn                = region_switch_plan_config.value.arn
                      cross_account_role = region_switch_plan_config.value.cross_account_role
                      external_id        = region_switch_plan_config.value.external_id

                    }
                  }
                  dynamic "custom_action_lambda_config" {
                    for_each = parallel_step.value.lambda[*]
                    content {
                      region_to_run          = custom_action_lambda_config.value.run_in
                      retry_interval_minutes = custom_action_lambda_config.value.retry_minutes
                      timeout_minutes        = parallel_step.value.timeout_minutes
                      dynamic "lambda" {
                        for_each = custom_action_lambda_config.value.functions
                        content {
                          arn                = lambda.value.arn
                          payload            = lambda.value.payload
                          cross_account_role = lambda.value.cross_account_role
                          external_id        = lambda.value.external_id

                        }
                      }
                      dynamic "ungraceful" {
                        for_each = custom_action_lambda_config.value.skip_unplanned ? [true] : []
                        content {
                          behavior = "skip"
                        }
                      }

                    }
                  }
                  dynamic "lambda_event_source_mapping_config" {
                    for_each = parallel_step.value.event_sources[*]
                    content {
                      action          = lambda_event_source_mapping_config.value.action
                      timeout_minutes = parallel_step.value.timeout_minutes
                      dynamic "region_event_source_mapping" {
                        for_each = lambda_event_source_mapping_config.value.mappings
                        content {
                          region             = region_event_source_mapping.key
                          arn                = region_event_source_mapping.value.arn
                          cross_account_role = region_event_source_mapping.value.cross_account_role
                          external_id        = region_event_source_mapping.value.external_id

                        }
                      }
                      dynamic "ungraceful" {
                        for_each = lambda_event_source_mapping_config.value.skip_unplanned ? [true] : []
                        content {
                          behavior = "skip"
                        }
                      }

                    }
                  }
                  dynamic "ec2_asg_capacity_increase_config" {
                    for_each = parallel_step.value.auto_scaling[*]
                    content {
                      target_percent                = ec2_asg_capacity_increase_config.value.target_percent
                      capacity_monitoring_approach  = ec2_asg_capacity_increase_config.value.capacity_from
                      wait_elb_target_group_healthy = ec2_asg_capacity_increase_config.value.wait_for_healthy_targets ? "enabled" : "disabled"
                      timeout_minutes               = parallel_step.value.timeout_minutes
                      dynamic "asg" {
                        for_each = ec2_asg_capacity_increase_config.value.groups
                        content {
                          arn                = asg.value.arn
                          cross_account_role = asg.value.cross_account_role
                          external_id        = asg.value.external_id

                        }
                      }
                      dynamic "ungraceful" {
                        for_each = ec2_asg_capacity_increase_config.value.minimum_percent_unplanned[*]
                        content {
                          minimum_success_percentage = ungraceful.value
                        }
                      }

                    }
                  }
                  dynamic "ecs_capacity_increase_config" {
                    for_each = parallel_step.value.ecs[*]
                    content {
                      target_percent                = ecs_capacity_increase_config.value.target_percent
                      capacity_monitoring_approach  = ecs_capacity_increase_config.value.capacity_from
                      wait_elb_target_group_healthy = ecs_capacity_increase_config.value.wait_for_healthy_targets ? "enabled" : "disabled"
                      timeout_minutes               = parallel_step.value.timeout_minutes
                      dynamic "service" {
                        for_each = ecs_capacity_increase_config.value.services
                        content {
                          cluster_arn        = service.value.cluster_arn
                          service_arn        = service.value.service_arn
                          cross_account_role = service.value.cross_account_role
                          external_id        = service.value.external_id

                        }
                      }
                      dynamic "ungraceful" {
                        for_each = ecs_capacity_increase_config.value.minimum_percent_unplanned[*]
                        content {
                          minimum_success_percentage = ungraceful.value
                        }
                      }

                    }
                  }
                  dynamic "eks_resource_scaling_config" {
                    for_each = parallel_step.value.eks[*]
                    content {
                      target_percent               = eks_resource_scaling_config.value.target_percent
                      capacity_monitoring_approach = eks_resource_scaling_config.value.capacity_from
                      timeout_minutes              = parallel_step.value.timeout_minutes
                      kubernetes_resource_type {
                        api_version = eks_resource_scaling_config.value.api_version
                        kind        = eks_resource_scaling_config.value.kind
                      }
                      dynamic "eks_clusters" {
                        for_each = eks_resource_scaling_config.value.clusters
                        content {
                          cluster_arn        = eks_clusters.value.arn
                          cross_account_role = eks_clusters.value.cross_account_role
                          external_id        = eks_clusters.value.external_id

                        }
                      }
                      dynamic "scaling_resources" {
                        for_each = eks_resource_scaling_config.value.workloads
                        content {
                          namespace = scaling_resources.value.namespace
                          dynamic "resources" {
                            for_each = scaling_resources.value.regions
                            content {
                              resource_name = resources.key
                              name          = resources.value.name
                              namespace     = scaling_resources.value.namespace
                              hpa_name      = resources.value.hpa_name
                            }
                          }

                        }
                      }
                      dynamic "ungraceful" {
                        for_each = eks_resource_scaling_config.value.minimum_percent_unplanned[*]
                        content {
                          minimum_success_percentage = ungraceful.value
                        }
                      }

                    }
                  }
                  dynamic "global_aurora_config" {
                    for_each = parallel_step.value.aurora_global[*]
                    content {
                      global_cluster_identifier = global_aurora_config.value.global_cluster_id
                      database_cluster_arns     = values(global_aurora_config.value.cluster_arns)
                      behavior                  = global_aurora_config.value.behavior
                      timeout_minutes           = parallel_step.value.timeout_minutes
                      cross_account_role        = global_aurora_config.value.cross_account_role
                      external_id               = global_aurora_config.value.external_id
                      dynamic "ungraceful" {
                        for_each = global_aurora_config.value.failover_unplanned ? [true] : []
                        content {
                          ungraceful = "failover"
                        }
                      }

                    }
                  }
                  dynamic "document_db_config" {
                    for_each = parallel_step.value.documentdb_global[*]
                    content {
                      global_cluster_identifier = document_db_config.value.global_cluster_id
                      database_cluster_arns     = values(document_db_config.value.cluster_arns)
                      behavior                  = document_db_config.value.behavior
                      timeout_minutes           = parallel_step.value.timeout_minutes
                      cross_account_role        = document_db_config.value.cross_account_role
                      external_id               = document_db_config.value.external_id
                      dynamic "ungraceful" {
                        for_each = document_db_config.value.failover_unplanned ? [true] : []
                        content {
                          ungraceful = "failover"
                        }
                      }

                    }
                  }
                  dynamic "neptune_global_database_config" {
                    for_each = parallel_step.value.neptune_global[*]
                    content {
                      global_cluster_identifier    = neptune_global_database_config.value.global_cluster_id
                      region_database_cluster_arns = neptune_global_database_config.value.cluster_arns
                      behavior                     = neptune_global_database_config.value.behavior
                      timeout_minutes              = parallel_step.value.timeout_minutes
                      cross_account_role           = neptune_global_database_config.value.cross_account_role
                      external_id                  = neptune_global_database_config.value.external_id
                      dynamic "ungraceful" {
                        for_each = neptune_global_database_config.value.failover_unplanned ? [true] : []
                        content {
                          ungraceful = "failover"
                        }
                      }

                    }
                  }
                  dynamic "aurora_provisioned_scaling_config" {
                    for_each = parallel_step.value.aurora_instance_scaling[*]
                    content {
                      global_cluster_identifier    = aurora_provisioned_scaling_config.value.global_cluster_id
                      region_database_cluster_arns = aurora_provisioned_scaling_config.value.cluster_arns
                      instance_arns                = aurora_provisioned_scaling_config.value.instance_arns
                      timeout_minutes              = parallel_step.value.timeout_minutes
                      cross_account_role           = aurora_provisioned_scaling_config.value.cross_account_role
                      external_id                  = aurora_provisioned_scaling_config.value.external_id

                    }
                  }
                  dynamic "aurora_serverless_scaling_config" {
                    for_each = parallel_step.value.aurora_serverless_scaling[*]
                    content {
                      global_cluster_identifier    = aurora_serverless_scaling_config.value.global_cluster_id
                      region_database_cluster_arns = aurora_serverless_scaling_config.value.cluster_arns
                      target_percent               = aurora_serverless_scaling_config.value.target_percent
                      timeout_minutes              = parallel_step.value.timeout_minutes
                      cross_account_role           = aurora_serverless_scaling_config.value.cross_account_role
                      external_id                  = aurora_serverless_scaling_config.value.external_id

                    }
                  }
                  dynamic "rds_promote_read_replica_config" {
                    for_each = parallel_step.value.rds_promote_replica[*]
                    content {
                      db_instance_arn_map = rds_promote_read_replica_config.value.instance_arns
                      timeout_minutes     = parallel_step.value.timeout_minutes
                      cross_account_role  = rds_promote_read_replica_config.value.cross_account_role
                      external_id         = rds_promote_read_replica_config.value.external_id

                    }
                  }
                  dynamic "rds_create_cross_region_read_replica_config" {
                    for_each = parallel_step.value.rds_create_replica[*]
                    content {
                      db_instance_arn_map = rds_create_cross_region_read_replica_config.value.instance_arns
                      timeout_minutes     = parallel_step.value.timeout_minutes
                      cross_account_role  = rds_create_cross_region_read_replica_config.value.cross_account_role
                      external_id         = rds_create_cross_region_read_replica_config.value.external_id

                    }
                  }
                  dynamic "rds_switchover_read_replica_config" {
                    for_each = parallel_step.value.rds_switchover_replica[*]
                    content {
                      db_instance_arn_map = rds_switchover_read_replica_config.value.instance_arns
                      timeout_minutes     = parallel_step.value.timeout_minutes
                      cross_account_role  = rds_switchover_read_replica_config.value.cross_account_role
                      external_id         = rds_switchover_read_replica_config.value.external_id
                      dynamic "ungraceful" {
                        for_each = rds_switchover_read_replica_config.value.promote_unplanned ? [true] : []
                        content {
                          ungraceful = "promoteReadReplica"
                        }
                      }

                    }
                  }
                  dynamic "arc_routing_control_config" {
                    for_each = parallel_step.value.routing_controls[*]
                    content {
                      timeout_minutes    = parallel_step.value.timeout_minutes
                      cross_account_role = arc_routing_control_config.value.cross_account_role
                      external_id        = arc_routing_control_config.value.external_id
                      dynamic "region_and_routing_controls" {
                        for_each = arc_routing_control_config.value.regions
                        content {
                          region = region_and_routing_controls.key
                          dynamic "routing_control" {
                            for_each = region_and_routing_controls.value
                            content {
                              routing_control_arn = startswith(routing_control.key, "arn:") ? routing_control.key : local.routing_control_arns[routing_control.key]
                              state               = routing_control.value
                            }
                          }

                        }
                      }

                    }
                  }
                  dynamic "route53_health_check_config" {
                    for_each = parallel_step.value.health_check[*]
                    content {
                      hosted_zone_id     = route53_health_check_config.value.zone_id
                      record_name        = route53_health_check_config.value.record_name
                      timeout_minutes    = parallel_step.value.timeout_minutes
                      cross_account_role = route53_health_check_config.value.cross_account_role
                      external_id        = route53_health_check_config.value.external_id
                      dynamic "record_set" {
                        for_each = route53_health_check_config.value.record_sets
                        content {
                          region                = record_set.key
                          record_set_identifier = record_set.value
                        }
                      }

                    }
                  }

                }
              }
            }
          }
        }
      }
    }
  }

  depends_on = [module.role]
}
