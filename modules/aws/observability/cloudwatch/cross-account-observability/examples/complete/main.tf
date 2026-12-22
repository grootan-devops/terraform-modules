terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Monitoring account: sink for an organization, with tags.
module "observability_sink" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "monitoring"

  tags = {
    Team = "observability"
  }

  sink = {
    create        = true
    source_org_id = "o-a1b2c3d4e5"
  }
}

# Source account: link to the sink from the monitoring stack (sink ARN passed in
# as a variable, placeholder shown here). Metrics, log groups and X-Ray traces.
# Filters (link.log_group_filter, link.metric_filter) are optional; their syntax is AWS's.
module "observability_link" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "source-link"

  link = {
    create         = true
    sink_arn       = "arn:aws:oam:us-east-1:111122223333:sink/0123abcd-1234-5678-90ab-cdef01234567"
    resource_types = ["AWS::CloudWatch::Metric", "AWS::Logs::LogGroup", "AWS::XRay::Trace"]
    label_template = "$AccountName"
  }
}

output "link_arns" {
  value = module.observability_link.link_arns
}
