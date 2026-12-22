# Composition test, plan only: security/kms and network/vpc feed the collection module, and a
# security/iam/role writer takes data_plane_policy_json. The key ARN, the aoss-data VPC endpoint ID
# and the writer role ARN are unknown at plan; the module must accept them.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition  = "aws"
      dns_suffix = "amazonaws.com"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
      name   = "us-east-1"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_data "aws_availability_zones" {
    defaults = {
      names    = ["us-east-1a", "us-east-1b", "us-east-1c"]
      zone_ids = ["use1-az1", "use1-az2", "use1-az4"]
    }
  }

  mock_data "aws_vpc_endpoint_service" {
    defaults = {
      service_name                  = "com.amazonaws.us-east-1.aoss-data"
      availability_zones            = ["us-east-1a", "us-east-1b", "us-east-1c"]
      private_dns_name              = "*.aoss.us-east-1.amazonaws.com"
      vpc_endpoint_policy_supported = true
    }
  }
}

run "kms_and_vpc_feed_the_collection" {
  command = plan

  assert {
    condition     = output.collection_name == "search-dev-catalog"
    error_message = "The collection must be named from the composition's application, environment and name."
  }

  assert {
    condition     = output.network_policy_name == "search-dev-catalog-net" && output.access_policy_name == "search-dev-catalog-data"
    error_message = "The network and data access policies must plan with an unknown key ARN, VPC endpoint ID and writer role ARN."
  }
}
