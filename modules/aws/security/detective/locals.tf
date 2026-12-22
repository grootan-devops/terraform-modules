locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # The graph this instance administers: the one it creates, or the caller's graph_arn.
  graph_arn = var.graph.create ? aws_detective_graph.this[0].graph_arn : var.graph_arn
}
