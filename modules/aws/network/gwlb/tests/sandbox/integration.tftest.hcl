# Sandbox integration test: applies real resources. Not part of the unit gate.
#
# Run from the module root against a sandbox account:
#   TF_VAR_network='{ vpc_id = "vpc-...", subnet_ids = ["subnet-a", "subnet-b", "subnet-c"] }' \
#     terraform test -test-directory=tests/sandbox
#
# network must name three subnets the account owns, in three Availability Zones of one VPC, each
# with at least 8 free IPv4 addresses. Deletion protection is off so the test can tear down.

variable "network" {
  description = "Sandbox VPC and three subnets in three Availability Zones, supplied by the runner."
  type = object({
    vpc_id     = string
    subnet_ids = list(string)
  })
}

variables {
  application = "sbx"
  environment = "dev"
  name        = "gwlb-it"

  load_balancer = {
    deletion_protection_enabled = false
  }

  target_groups = {
    appliances = {}
  }

  listener = {
    target_group = "appliances"
  }

  endpoint_service = {
    acceptance_required = true
  }
}

# GWLB, GENEVE target group, listener and endpoint service with no targets.
run "create" {
  command = apply

  assert {
    condition     = can(regex(":loadbalancer/gwy/", aws_lb.this.arn)) && startswith(output.arn_suffix, "gwy/")
    error_message = "The load balancer must be a gateway load balancer."
  }

  assert {
    condition     = startswith(output.endpoint_service_name, "com.amazonaws.vpce.") && length(output.endpoint_service_availability_zones) == length(var.network.subnet_ids)
    error_message = "The endpoint service must be available in every GWLB Availability Zone."
  }

  # Tag-after-create: the provider tags GENEVE target groups and gateway listeners after create.
  assert {
    condition     = lookup(aws_lb_target_group.this["appliances"].tags_all, "ManagedBy", null) == "Terraform" && lookup(aws_lb_listener.this.tags_all, "ManagedBy", null) == "Terraform"
    error_message = "GENEVE target group and gateway listener tags must be present after create."
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].stickiness[0].enabled == false
    error_message = "Stickiness must read back disabled (5-tuple)."
  }
}

# Spec O15: the disabled stickiness block is accepted, then enabled, then disabled again.
run "stickiness_enabled" {
  command = apply

  variables {
    target_groups = {
      appliances = { stickiness = { type = "source_ip_dest_ip_proto" } }
    }
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].stickiness[0].enabled == true && aws_lb_target_group.this["appliances"].stickiness[0].type == "source_ip_dest_ip_proto"
    error_message = "3-tuple stickiness must apply."
  }

  assert {
    condition     = aws_lb_target_group.this["appliances"].arn == run.create.target_group_arns["appliances"]
    error_message = "Changing stickiness must not replace the target group."
  }
}

run "stickiness_disabled_again" {
  command = apply

  assert {
    condition     = aws_lb_target_group.this["appliances"].stickiness[0].enabled == false
    error_message = "Removing stickiness must disable it in AWS."
  }
}

# Spec O4: removing a subnet plans as an in-place update (the ARN stays known and unchanged).
# AWS rejects it at apply, so this run only plans. Applying it is a manual check (README).
run "subnet_removal_plans_in_place" {
  command = plan

  variables {
    network = {
      vpc_id     = var.network.vpc_id
      subnet_ids = slice(var.network.subnet_ids, 0, length(var.network.subnet_ids) - 1)
    }
  }

  assert {
    condition     = aws_lb.this.arn == run.create.arn
    error_message = "A subnet removal must plan in place, not as a replacement."
  }
}
