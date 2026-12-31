resource "aws_appsync_source_api_association" "this" {
  for_each = local.merged_sources

  merged_api_id                 = aws_appsync_graphql_api.this.id
  source_api_arn                = each.value.api_arn
  description                   = each.value.description
  source_api_association_config = [{ merge_type = each.value.auto_merge ? "AUTO_MERGE" : "MANUAL_MERGE" }]

  lifecycle {
    precondition {
      condition     = split(":", each.value.api_arn)[3] == data.aws_region.current.region
      error_message = "merged_api.sources[\"${each.key}\"].api_arn is in ${split(":", each.value.api_arn)[3]}. AWS merges only APIs of the same Region, here ${data.aws_region.current.region}."
    }
  }

  depends_on = [module.merge_role]
}
