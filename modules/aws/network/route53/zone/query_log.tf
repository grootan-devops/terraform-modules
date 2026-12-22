# Creation fails with InsufficientCloudWatchLogsResourcePolicy until the caller's us-east-1 resource
# policy lets route53.amazonaws.com write to the group.
resource "aws_route53_query_log" "this" {
  for_each = local.logging_enabled ? toset(["this"]) : toset([])
  provider = aws.us_east_1

  zone_id                  = aws_route53_zone.this.zone_id
  cloudwatch_log_group_arn = module.query_log_group[each.key].arn
}
