mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
      arn        = "arn:aws:iam::111122223333:role/terraform"
      user_id    = "AROAEXAMPLEID:terraform"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region      = "us-east-1"
      name        = "us-east-1"
      description = "US East (N. Virginia)"
      endpoint    = "ec2.us-east-1.amazonaws.com"
    }
  }

  mock_data "aws_availability_zones" {
    defaults = {
      names    = ["us-east-1a", "us-east-1b", "us-east-1c"]
      zone_ids = ["use1-az1", "use1-az2", "use1-az3"]
    }
  }
}

mock_provider "aws" {
  alias = "replica"
}

# Plan only: the key, VPC, subnets and topic are unknown until apply, so the resolver's key and
# subnet checks are deferred; the unit test covers them with known values.
run "dns_hub_plan" {
  command = plan

  assert {
    condition     = output.query_log_group_arn_in_key_policy == "arn:aws:logs:us-east-1:111122223333:log-group:${output.resolver.log_group_name}"
    error_message = "The key policy's S1 encryption context names the query log group the resolver creates."
  }

  assert {
    condition     = output.resolver.log_group_name == "/aws/route53resolver/${output.resolver.name}/query-logs"
    error_message = "The query log group follows the resolver's rendered name."
  }

  assert {
    condition     = keys(output.resolver.rule_arns) == ["onprem"] && length(output.resolver.rule_association_ids) == 0
    error_message = "rule_arns is a map keyed by rule key, ready for security/ram; the hub associates the unshared rule with no VPC."
  }

  assert {
    condition     = toset(keys(output.resolver.endpoint_ids)) == toset(["inbound", "outbound"]) && toset(keys(output.resolver.security_group_ids)) == toset(["inbound", "outbound"])
    error_message = "Both endpoints and their security groups are planned."
  }

  assert {
    condition     = length(output.vpc.private_subnet_ids) == 2 && length(distinct(output.vpc.availability_zone_names)) == 2
    error_message = "The endpoints use the VPC's two private subnets, one in each of two AZs."
  }
}
