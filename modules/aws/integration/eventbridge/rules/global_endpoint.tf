resource "aws_cloudwatch_event_endpoint" "this" {
  count = var.global_endpoint == null ? 0 : 1

  name        = local.rendered_name
  description = var.global_endpoint.description
  role_arn    = var.global_endpoint.replication ? local.replication_role_arn : null

  event_bus {
    event_bus_arn = local.bus_arn
  }

  event_bus {
    event_bus_arn = var.global_endpoint.secondary_bus_arn
  }

  replication_config {
    state = var.global_endpoint.replication ? "ENABLED" : "DISABLED"
  }

  routing_config {
    failover_config {
      primary {
        health_check = var.global_endpoint.health_check_arn
      }

      secondary {
        route = split(":", var.global_endpoint.secondary_bus_arn)[3]
      }
    }
  }

  lifecycle {
    precondition {
      condition     = split(":", var.global_endpoint.secondary_bus_arn)[3] != data.aws_region.current.region && split(":", var.global_endpoint.secondary_bus_arn)[4] == data.aws_caller_identity.current.account_id && split(":event-bus/", var.global_endpoint.secondary_bus_arn)[1] == local.bus_name
      error_message = "global_endpoint.secondary_bus_arn must be the bus ${local.bus_name} of account ${data.aws_caller_identity.current.account_id} in a Region other than ${data.aws_region.current.region}: AWS wants the same name in both Regions. Got ${var.global_endpoint.secondary_bus_arn}."
    }
  }

  depends_on = [module.replication_role]
}
