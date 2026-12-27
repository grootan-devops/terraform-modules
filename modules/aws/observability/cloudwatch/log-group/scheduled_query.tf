resource "aws_cloudcontrolapi_resource" "scheduled_query" {
  for_each = var.scheduled_queries

  type_name = "AWS::Logs::ScheduledQuery"

  desired_state = jsonencode(merge(
    {
      Name               = "${local.rendered_name}-${each.key}"
      Description        = each.value.description
      QueryLanguage      = each.value.language
      QueryString        = each.value.query
      ScheduleExpression = each.value.schedule
      Timezone           = each.value.timezone
      StartTimeOffset    = each.value.window_minutes * 60
      ExecutionRoleArn   = local.query_role_arn
      State              = each.value.enabled ? "ENABLED" : "DISABLED"
      Tags = [
        for tag, value in merge(local.tags, { Name = "${local.rendered_name}-${each.key}" }) : { Key = tag, Value = value }
      ]
    },
    each.value.language == "SQL" ? {} : {
      LogGroupIdentifiers = concat([aws_cloudwatch_log_group.this.arn], each.value.more_log_group_arns)
    },
    each.value.s3 == null ? {} : {
      DestinationConfiguration = {
        S3Configuration = {
          DestinationIdentifier = "s3://${split(":", each.value.s3.bucket_arn)[5]}/${each.value.s3.path}"
          RoleArn               = local.query_delivery_role_arn
        }
      }
    },
  ))

  depends_on = [module.query_role, module.query_delivery_role]
}
