resource "aws_inspector2_filter" "this" {
  for_each = var.filters

  name        = "${local.rendered_name}-${each.key}"
  action      = each.value.suppress ? "SUPPRESS" : "NONE"
  description = each.value.description
  reason      = each.value.reason
  tags        = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  filter_criteria {
    dynamic "aws_account_id" {
      for_each = lookup(each.value.match, "aws_account_id", [])

      content {
        comparison = aws_account_id.value.comparison
        value      = aws_account_id.value.value
      }
    }

    dynamic "code_repository_project_name" {
      for_each = lookup(each.value.match, "code_repository_project_name", [])

      content {
        comparison = code_repository_project_name.value.comparison
        value      = code_repository_project_name.value.value
      }
    }

    dynamic "code_repository_provider_type" {
      for_each = lookup(each.value.match, "code_repository_provider_type", [])

      content {
        comparison = code_repository_provider_type.value.comparison
        value      = code_repository_provider_type.value.value
      }
    }

    dynamic "code_vulnerability_detector_name" {
      for_each = lookup(each.value.match, "code_vulnerability_detector_name", [])

      content {
        comparison = code_vulnerability_detector_name.value.comparison
        value      = code_vulnerability_detector_name.value.value
      }
    }

    dynamic "code_vulnerability_detector_tags" {
      for_each = lookup(each.value.match, "code_vulnerability_detector_tags", [])

      content {
        comparison = code_vulnerability_detector_tags.value.comparison
        value      = code_vulnerability_detector_tags.value.value
      }
    }

    dynamic "code_vulnerability_file_path" {
      for_each = lookup(each.value.match, "code_vulnerability_file_path", [])

      content {
        comparison = code_vulnerability_file_path.value.comparison
        value      = code_vulnerability_file_path.value.value
      }
    }

    dynamic "component_id" {
      for_each = lookup(each.value.match, "component_id", [])

      content {
        comparison = component_id.value.comparison
        value      = component_id.value.value
      }
    }

    dynamic "component_type" {
      for_each = lookup(each.value.match, "component_type", [])

      content {
        comparison = component_type.value.comparison
        value      = component_type.value.value
      }
    }

    dynamic "ec2_instance_image_id" {
      for_each = lookup(each.value.match, "ec2_instance_image_id", [])

      content {
        comparison = ec2_instance_image_id.value.comparison
        value      = ec2_instance_image_id.value.value
      }
    }

    dynamic "ec2_instance_subnet_id" {
      for_each = lookup(each.value.match, "ec2_instance_subnet_id", [])

      content {
        comparison = ec2_instance_subnet_id.value.comparison
        value      = ec2_instance_subnet_id.value.value
      }
    }

    dynamic "ec2_instance_vpc_id" {
      for_each = lookup(each.value.match, "ec2_instance_vpc_id", [])

      content {
        comparison = ec2_instance_vpc_id.value.comparison
        value      = ec2_instance_vpc_id.value.value
      }
    }

    dynamic "ecr_image_architecture" {
      for_each = lookup(each.value.match, "ecr_image_architecture", [])

      content {
        comparison = ecr_image_architecture.value.comparison
        value      = ecr_image_architecture.value.value
      }
    }

    dynamic "ecr_image_hash" {
      for_each = lookup(each.value.match, "ecr_image_hash", [])

      content {
        comparison = ecr_image_hash.value.comparison
        value      = ecr_image_hash.value.value
      }
    }

    dynamic "ecr_image_in_use_count" {
      for_each = lookup(each.value.match, "ecr_image_in_use_count", [])

      content {
        lower_inclusive = ecr_image_in_use_count.value.min
        upper_inclusive = ecr_image_in_use_count.value.max
      }
    }

    dynamic "ecr_image_last_in_use_at" {
      for_each = lookup(each.value.match, "ecr_image_last_in_use_at", [])

      content {
        start_inclusive = ecr_image_last_in_use_at.value.start
        end_inclusive   = ecr_image_last_in_use_at.value.end
      }
    }

    dynamic "ecr_image_pushed_at" {
      for_each = lookup(each.value.match, "ecr_image_pushed_at", [])

      content {
        start_inclusive = ecr_image_pushed_at.value.start
        end_inclusive   = ecr_image_pushed_at.value.end
      }
    }

    dynamic "ecr_image_registry" {
      for_each = lookup(each.value.match, "ecr_image_registry", [])

      content {
        comparison = ecr_image_registry.value.comparison
        value      = ecr_image_registry.value.value
      }
    }

    dynamic "ecr_image_repository_name" {
      for_each = lookup(each.value.match, "ecr_image_repository_name", [])

      content {
        comparison = ecr_image_repository_name.value.comparison
        value      = ecr_image_repository_name.value.value
      }
    }

    dynamic "ecr_image_tags" {
      for_each = lookup(each.value.match, "ecr_image_tags", [])

      content {
        comparison = ecr_image_tags.value.comparison
        value      = ecr_image_tags.value.value
      }
    }

    dynamic "epss_score" {
      for_each = lookup(each.value.match, "epss_score", [])

      content {
        lower_inclusive = epss_score.value.min
        upper_inclusive = epss_score.value.max
      }
    }

    dynamic "exploit_available" {
      for_each = lookup(each.value.match, "exploit_available", [])

      content {
        comparison = exploit_available.value.comparison
        value      = exploit_available.value.value
      }
    }

    dynamic "finding_arn" {
      for_each = lookup(each.value.match, "finding_arn", [])

      content {
        comparison = finding_arn.value.comparison
        value      = finding_arn.value.value
      }
    }

    dynamic "finding_status" {
      for_each = lookup(each.value.match, "finding_status", [])

      content {
        comparison = finding_status.value.comparison
        value      = finding_status.value.value
      }
    }

    dynamic "finding_type" {
      for_each = lookup(each.value.match, "finding_type", [])

      content {
        comparison = finding_type.value.comparison
        value      = finding_type.value.value
      }
    }

    dynamic "first_observed_at" {
      for_each = lookup(each.value.match, "first_observed_at", [])

      content {
        start_inclusive = first_observed_at.value.start
        end_inclusive   = first_observed_at.value.end
      }
    }

    dynamic "fix_available" {
      for_each = lookup(each.value.match, "fix_available", [])

      content {
        comparison = fix_available.value.comparison
        value      = fix_available.value.value
      }
    }

    dynamic "inspector_score" {
      for_each = lookup(each.value.match, "inspector_score", [])

      content {
        lower_inclusive = inspector_score.value.min
        upper_inclusive = inspector_score.value.max
      }
    }

    dynamic "lambda_function_execution_role_arn" {
      for_each = lookup(each.value.match, "lambda_function_execution_role_arn", [])

      content {
        comparison = lambda_function_execution_role_arn.value.comparison
        value      = lambda_function_execution_role_arn.value.value
      }
    }

    dynamic "lambda_function_last_modified_at" {
      for_each = lookup(each.value.match, "lambda_function_last_modified_at", [])

      content {
        start_inclusive = lambda_function_last_modified_at.value.start
        end_inclusive   = lambda_function_last_modified_at.value.end
      }
    }

    dynamic "lambda_function_layers" {
      for_each = lookup(each.value.match, "lambda_function_layers", [])

      content {
        comparison = lambda_function_layers.value.comparison
        value      = lambda_function_layers.value.value
      }
    }

    dynamic "lambda_function_name" {
      for_each = lookup(each.value.match, "lambda_function_name", [])

      content {
        comparison = lambda_function_name.value.comparison
        value      = lambda_function_name.value.value
      }
    }

    dynamic "lambda_function_runtime" {
      for_each = lookup(each.value.match, "lambda_function_runtime", [])

      content {
        comparison = lambda_function_runtime.value.comparison
        value      = lambda_function_runtime.value.value
      }
    }

    dynamic "last_observed_at" {
      for_each = lookup(each.value.match, "last_observed_at", [])

      content {
        start_inclusive = last_observed_at.value.start
        end_inclusive   = last_observed_at.value.end
      }
    }

    dynamic "network_protocol" {
      for_each = lookup(each.value.match, "network_protocol", [])

      content {
        comparison = network_protocol.value.comparison
        value      = network_protocol.value.value
      }
    }

    dynamic "port_range" {
      for_each = lookup(each.value.match, "port_range", [])

      content {
        begin_inclusive = port_range.value.min
        end_inclusive   = port_range.value.max
      }
    }

    dynamic "related_vulnerabilities" {
      for_each = lookup(each.value.match, "related_vulnerabilities", [])

      content {
        comparison = related_vulnerabilities.value.comparison
        value      = related_vulnerabilities.value.value
      }
    }

    dynamic "resource_id" {
      for_each = lookup(each.value.match, "resource_id", [])

      content {
        comparison = resource_id.value.comparison
        value      = resource_id.value.value
      }
    }

    dynamic "resource_tags" {
      for_each = lookup(each.value.match, "resource_tags", [])

      content {
        comparison = resource_tags.value.comparison
        key        = resource_tags.value.key
        value      = resource_tags.value.value
      }
    }

    dynamic "resource_type" {
      for_each = lookup(each.value.match, "resource_type", [])

      content {
        comparison = resource_type.value.comparison
        value      = resource_type.value.value
      }
    }

    dynamic "severity" {
      for_each = lookup(each.value.match, "severity", [])

      content {
        comparison = severity.value.comparison
        value      = severity.value.value
      }
    }

    dynamic "title" {
      for_each = lookup(each.value.match, "title", [])

      content {
        comparison = title.value.comparison
        value      = title.value.value
      }
    }

    dynamic "updated_at" {
      for_each = lookup(each.value.match, "updated_at", [])

      content {
        start_inclusive = updated_at.value.start
        end_inclusive   = updated_at.value.end
      }
    }

    dynamic "vendor_severity" {
      for_each = lookup(each.value.match, "vendor_severity", [])

      content {
        comparison = vendor_severity.value.comparison
        value      = vendor_severity.value.value
      }
    }

    dynamic "vulnerability_id" {
      for_each = lookup(each.value.match, "vulnerability_id", [])

      content {
        comparison = vulnerability_id.value.comparison
        value      = vulnerability_id.value.value
      }
    }

    dynamic "vulnerability_source" {
      for_each = lookup(each.value.match, "vulnerability_source", [])

      content {
        comparison = vulnerability_source.value.comparison
        value      = vulnerability_source.value.value
      }
    }

    dynamic "vulnerable_packages" {
      for_each = each.value.packages

      content {
        dynamic "architecture" {
          for_each = vulnerable_packages.value.architecture == null ? [] : [vulnerable_packages.value.architecture]

          content {
            comparison = "EQUALS"
            value      = architecture.value
          }
        }

        dynamic "file_path" {
          for_each = vulnerable_packages.value.file_path == null ? [] : [vulnerable_packages.value.file_path]

          content {
            comparison = "EQUALS"
            value      = file_path.value
          }
        }

        dynamic "name" {
          for_each = vulnerable_packages.value.name == null ? [] : [vulnerable_packages.value.name]

          content {
            comparison = "EQUALS"
            value      = name.value
          }
        }

        dynamic "release" {
          for_each = vulnerable_packages.value.release == null ? [] : [vulnerable_packages.value.release]

          content {
            comparison = "EQUALS"
            value      = release.value
          }
        }

        dynamic "source_lambda_layer_arn" {
          for_each = vulnerable_packages.value.source_lambda_layer_arn == null ? [] : [vulnerable_packages.value.source_lambda_layer_arn]

          content {
            comparison = "EQUALS"
            value      = source_lambda_layer_arn.value
          }
        }

        dynamic "source_layer_hash" {
          for_each = vulnerable_packages.value.source_layer_hash == null ? [] : [vulnerable_packages.value.source_layer_hash]

          content {
            comparison = "EQUALS"
            value      = source_layer_hash.value
          }
        }

        dynamic "version" {
          for_each = vulnerable_packages.value.version == null ? [] : [vulnerable_packages.value.version]

          content {
            comparison = "EQUALS"
            value      = version.value
          }
        }

        dynamic "epoch" {
          for_each = vulnerable_packages.value.epoch == null ? [] : [vulnerable_packages.value.epoch]

          content {
            lower_inclusive = epoch.value
            upper_inclusive = epoch.value
          }
        }
      }
    }
  }

  depends_on = [aws_inspector2_enabler.this]
}
