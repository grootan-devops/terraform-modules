resource "aws_observabilityadmin_telemetry_evaluation" "this" {
  for_each = var.evaluation.create ? toset(["this"]) : toset([])

  all_regions = var.evaluation.all_regions ? true : null
  regions     = length(var.evaluation.regions) > 0 ? sort(tolist(var.evaluation.regions)) : null
}
