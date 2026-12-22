locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  subnet_azs = [for subnet in values(data.aws_subnet.this) : subnet.availability_zone]

  # Statements of each endpoint policy. Statement is an object or a list; both are accepted.
  policy_statements = {
    for key, e in var.endpoints : key => try(tolist(jsondecode(e.policy).Statement), [jsondecode(e.policy).Statement], [])
  }

  # True when a statement allows every principal on every resource. Covers the string form and {"AWS": "*"}.
  policy_open = {
    for key, statements in local.policy_statements : key => anytrue([
      for s in statements :
      try(s.Effect, "") == "Allow" && (try(s.Principal, null) == "*" || try(s.Principal.AWS, null) == "*") && try(s.Resource, "") == "*"
    ])
  }

  endpoint_tags = {
    for key, e in var.endpoints : key => merge(var.tags, e.tags, {
      Application = var.application
      Environment = var.environment
      Name        = "${local.rendered_name}-${key}"
      ManagedBy   = "Terraform"
    })
  }
}
