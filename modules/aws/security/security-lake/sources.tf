resource "aws_securitylake_aws_log_source" "this" {
  for_each = var.sources

  source {
    source_name    = each.key
    source_version = each.value.version
    accounts       = each.value.accounts
    regions        = local.source_regions[each.key]
  }

  lifecycle {
    precondition {
      condition     = length(setsubtract(local.source_regions[each.key], local.all_regions)) == 0
      error_message = "sources[\"${each.key}\"].regions may have only Regions with a data lake: ${join(", ", local.all_regions)}. Add the others to other_regions first."
    }
  }

  depends_on = [aws_securitylake_data_lake.this, aws_securitylake_data_lake.other]
}

check "waf_of_cloudfront" {
  assert {
    condition     = data.aws_partition.current.partition != "aws" || try(contains(local.source_regions["WAF"], "us-east-1"), true)
    error_message = "sources[\"WAF\"] collects in ${join(", ", try(local.source_regions["WAF"], []))}, but WAF writes the logs of CloudFront only in us-east-1, so they are missing. Add us-east-1 to other_regions and to regions of the source. Without a web ACL on CloudFront nothing is missing."
  }
}

resource "aws_securitylake_custom_log_source" "this" {
  for_each = local.custom_sources

  region         = each.value.region
  source_name    = each.value.name
  source_version = each.value.version
  event_classes  = each.value.event_classes

  configuration {
    crawler_configuration {
      role_arn = local.crawler_role_arns[each.value.name]
    }

    provider_identity {
      principal   = each.value.principal
      external_id = each.value.external_id
    }
  }

  lifecycle {
    precondition {
      condition     = contains(local.all_regions, each.value.region)
      error_message = "custom_sources[\"${each.value.name}\"].regions may have only Regions with a data lake: ${join(", ", local.all_regions)}. Add ${each.value.region} to other_regions first."
    }
  }

  depends_on = [aws_securitylake_data_lake.this, aws_securitylake_data_lake.other, module.crawler_role]
}
