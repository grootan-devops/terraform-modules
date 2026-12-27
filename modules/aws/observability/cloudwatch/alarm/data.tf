data "aws_region" "current" {
  count = length(var.log_alarms) > 0 ? 1 : 0
}
