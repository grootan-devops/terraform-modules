resource "aws_observabilityadmin_telemetry_pipeline" "this" {
  for_each = var.pipelines

  name = each.key
  tags = local.tags

  configuration {
    body = local.pipeline_bodies[each.key]
  }

  depends_on = [module.role]
}
