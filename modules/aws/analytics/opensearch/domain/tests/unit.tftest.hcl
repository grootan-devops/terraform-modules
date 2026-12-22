# Every run uses the mock provider; nothing reaches AWS. Plan runs come first; values the provider
# computes (ARNs, endpoints) are unknown at plan, so the command = apply run at the end reads them
# from the mock. The three child modules stay real so their inputs are validated; their data sources
# take the same mock_data defaults. Targets the latest Terraform release.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "us-east-1"
    }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_data "aws_subnet" {
    defaults = {
      vpc_id            = "vpc-0a1b2c3d4e5f60718"
      availability_zone = "us-east-1a"
    }
  }

  mock_resource "aws_opensearch_domain" {
    defaults = {
      arn                   = "arn:aws:es:us-east-1:111122223333:domain/shop-dev-search"
      domain_id             = "111122223333/shop-dev-search"
      endpoint              = "vpc-shop-dev-search-abc123.us-east-1.es.amazonaws.com"
      endpoint_v2           = "vpc-shop-dev-search-abc123.us-east-1.on.aws"
      dashboard_endpoint    = "vpc-shop-dev-search-abc123.us-east-1.es.amazonaws.com/_dashboards"
      dashboard_endpoint_v2 = "vpc-shop-dev-search-abc123.us-east-1.on.aws/_dashboards"
    }
  }

  mock_resource "aws_security_group" {
    defaults = {
      id = "sg-0f0e0d0c0b0a09080"
    }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/opensearch/domains/shop-dev-search/x"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/shop-dev-search-cognito"
    }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:shop-dev-search"
    }
  }
}

# Second and third subnets sit in their own zones; the first takes the mock_data default zone.
override_data {
  target = data.aws_subnet.this["subnet-0a1b2c3d4e5f60712"]
  values = {
    vpc_id            = "vpc-0a1b2c3d4e5f60718"
    availability_zone = "us-east-1b"
  }
}

override_data {
  target = data.aws_subnet.this["subnet-0a1b2c3d4e5f60713"]
  values = {
    vpc_id            = "vpc-0a1b2c3d4e5f60718"
    availability_zone = "us-east-1c"
  }
}

variables {
  application = "shop"
  environment = "dev"
  name        = "search"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
  network = {
    vpc_id     = "vpc-0a1b2c3d4e5f60718"
    subnet_ids = ["subnet-0a1b2c3d4e5f60711"]
  }
  fine_grained_access = {
    master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
  }
}

# ---------------------------------------------------------------------------
# Baseline
# ---------------------------------------------------------------------------

run "defaults_single_az_vpc_domain" {
  command = plan

  assert {
    condition     = aws_opensearch_domain.this.domain_name == "shop-dev-search" && aws_opensearch_domain.this.engine_version == "OpenSearch_3.9"
    error_message = "The domain must be named shop-dev-search on OpenSearch_3.9."
  }

  assert {
    condition = (
      aws_opensearch_domain.this.cluster_config[0].instance_type == "r7g.large.search" &&
      aws_opensearch_domain.this.cluster_config[0].instance_count == 2 &&
      aws_opensearch_domain.this.cluster_config[0].dedicated_master_enabled == false &&
      aws_opensearch_domain.this.cluster_config[0].dedicated_master_count == null &&
      aws_opensearch_domain.this.cluster_config[0].multi_az_with_standby_enabled == false &&
      aws_opensearch_domain.this.cluster_config[0].zone_awareness_enabled == false &&
      length(aws_opensearch_domain.this.cluster_config[0].zone_awareness_config) == 0 &&
      aws_opensearch_domain.this.cluster_config[0].warm_enabled == false
    )
    error_message = "Defaults must be single-AZ: two r7g.large.search data nodes, no dedicated master, no standby, no zone awareness, no warm."
  }

  assert {
    condition     = aws_opensearch_domain.this.encrypt_at_rest[0].enabled && aws_opensearch_domain.this.encrypt_at_rest[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
    error_message = "Encryption at rest must use the caller's key ARN."
  }

  assert {
    condition = (
      aws_opensearch_domain.this.node_to_node_encryption[0].enabled &&
      aws_opensearch_domain.this.domain_endpoint_options[0].enforce_https &&
      aws_opensearch_domain.this.domain_endpoint_options[0].tls_security_policy == "Policy-Min-TLS-1-2-PFS-2023-10" &&
      aws_opensearch_domain.this.domain_endpoint_options[0].custom_endpoint_enabled == false
    )
    error_message = "Node-to-node encryption, HTTPS and the TLS 1.2 PFS policy must be on by default."
  }

  assert {
    condition = (
      aws_opensearch_domain.this.advanced_security_options[0].enabled &&
      aws_opensearch_domain.this.advanced_security_options[0].internal_user_database_enabled == false &&
      aws_opensearch_domain.this.advanced_security_options[0].master_user_options[0].master_user_arn == "arn:aws:iam::111122223333:role/search-admin" &&
      aws_opensearch_domain.this.advanced_security_options[0].master_user_options[0].master_user_password == null &&
      length(aws_opensearch_domain.this.advanced_security_options[0].jwt_options) == 0
    )
    error_message = "FGAC must be on with an IAM master user and no internal user database or password."
  }

  assert {
    condition = (
      aws_opensearch_domain.this.ebs_options[0].ebs_enabled &&
      aws_opensearch_domain.this.ebs_options[0].volume_type == "gp3" &&
      aws_opensearch_domain.this.ebs_options[0].volume_size == 100 &&
      aws_opensearch_domain.this.ebs_options[0].throughput == 125
    )
    error_message = "Default storage must be 100 GiB gp3 at 125 MiB/s."
  }

  assert {
    condition = (
      aws_opensearch_domain.this.auto_tune_options[0].desired_state == "ENABLED" &&
      aws_opensearch_domain.this.auto_tune_options[0].use_off_peak_window &&
      aws_opensearch_domain.this.off_peak_window_options[0].enabled &&
      aws_opensearch_domain.this.software_update_options[0].auto_software_update_enabled &&
      length(aws_opensearch_domain.this.deployment_strategy_options) == 0
    )
    error_message = "Auto-Tune, the off-peak window and automatic software updates must be on by default."
  }

  assert {
    condition     = toset([for option in aws_opensearch_domain.this.log_publishing_options : option.log_type]) == toset(["ES_APPLICATION_LOGS", "AUDIT_LOGS"]) && alltrue([for option in aws_opensearch_domain.this.log_publishing_options : option.enabled])
    error_message = "Application and audit logs must be published by default."
  }

  assert {
    condition     = toset(keys(module.log_group)) == toset(["ES_APPLICATION_LOGS", "AUDIT_LOGS"]) && module.log_group["AUDIT_LOGS"].name == "/aws/opensearch/domains/shop-dev-search/audit-logs" && module.log_group["ES_APPLICATION_LOGS"].name == "/aws/opensearch/domains/shop-dev-search/application-logs"
    error_message = "One log group per default log type, named /aws/opensearch/domains/<domain>/<type>."
  }

  assert {
    condition     = toset(aws_opensearch_domain.this.vpc_options[0].subnet_ids) == toset(["subnet-0a1b2c3d4e5f60711"]) && length(aws_security_group.this) == 1 && aws_security_group.this[0].vpc_id == "vpc-0a1b2c3d4e5f60718"
    error_message = "The domain must sit in the given subnet with the module's security group."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.this) == 0
    error_message = "No ingress rule without ingress_security_group_ids."
  }

  assert {
    condition     = length(module.cognito_role) == 0 && length(aws_opensearch_domain_saml_options.this) == 0 && length(aws_opensearch_domain.this.cognito_options) == 0
    error_message = "No Cognito role, Cognito options or SAML options by default."
  }

  assert {
    condition     = output.alarm_arns == {} && output.role_arn == null && output.endpoint_v2 == null && output.dashboard_endpoint_v2 == null
    error_message = "alarm_arns must be empty and role_arn, endpoint_v2 and dashboard_endpoint_v2 null by default."
  }
}

run "tags_merge_and_governance_win" {
  command = plan

  variables {
    tags = {
      CostCentre = "cc-42"
      Name       = "caller-name"
      ManagedBy  = "someone"
    }
    network = {
      vpc_id                     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids                 = ["subnet-0a1b2c3d4e5f60711"]
      ingress_security_group_ids = ["sg-0123456789abcdef0"]
    }
  }

  assert {
    condition = alltrue([
      for tags in [aws_opensearch_domain.this.tags, aws_security_group.this[0].tags] :
      tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-search", ManagedBy = "Terraform", CostCentre = "cc-42" })
    ])
    error_message = "Domain and security group must carry the four governance tags (which win) plus caller tags."
  }

  assert {
    condition     = aws_vpc_security_group_ingress_rule.this["sg-0123456789abcdef0"].tags["Name"] == "shop-dev-search-https-sg-0123456789abcdef0" && aws_vpc_security_group_ingress_rule.this["sg-0123456789abcdef0"].tags["ManagedBy"] == "Terraform" && aws_vpc_security_group_ingress_rule.this["sg-0123456789abcdef0"].tags["CostCentre"] == "cc-42"
    error_message = "The ingress rule overrides only Name."
  }
}

run "name_truncates_to_28_with_stable_hash" {
  command = plan

  variables {
    name = "catalogue-search-primary"
  }

  assert {
    condition     = aws_opensearch_domain.this.domain_name == "${substr("shop-dev-catalogue-search-primary", 0, 23)}-${substr(md5("shop-dev-catalogue-search-primary"), 0, 4)}" && length(aws_opensearch_domain.this.domain_name) == 28
    error_message = "A rendered name over 28 characters must become the first 23 characters, -, and 4 MD5 characters."
  }

  assert {
    condition     = aws_security_group.this[0].name == "shop-dev-catalogue-search-primary" && aws_opensearch_domain.this.tags["Name"] == "shop-dev-catalogue-search-primary"
    error_message = "Other names and the Name tag keep the full rendered name."
  }

  assert {
    condition     = module.log_group["AUDIT_LOGS"].name == "/aws/opensearch/domains/${aws_opensearch_domain.this.domain_name}/audit-logs"
    error_message = "Log group names use the truncated domain name."
  }
}

run "kms_key_id_form_is_normalised_to_arn" {
  command = plan

  variables {
    kms_key_arn = "6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
  }

  assert {
    condition     = aws_opensearch_domain.this.encrypt_at_rest[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
    error_message = "A key ID must be passed to the domain as the key ARN read back from KMS."
  }
}

run "access_and_client_policies_least_privilege" {
  command = plan

  assert {
    condition = (
      jsondecode(aws_opensearch_domain.this.access_policies).Statement[0].Principal.AWS == ["arn:aws:iam::111122223333:root"] &&
      jsondecode(aws_opensearch_domain.this.access_policies).Statement[0].Action == "es:ESHttp*" &&
      jsondecode(aws_opensearch_domain.this.access_policies).Statement[0].Resource == "arn:aws:es:us-east-1:111122223333:domain/shop-dev-search/*" &&
      !can(jsondecode(aws_opensearch_domain.this.access_policies).Statement[0].Condition)
    )
    error_message = "The default access policy must grant es:ESHttp* on the domain's subresources to the account root only."
  }

  assert {
    condition = (
      jsondecode(output.client_policy_json).Statement[0].Action == "es:ESHttp*" &&
      jsondecode(output.client_policy_json).Statement[0].Resource == "arn:aws:es:us-east-1:111122223333:domain/shop-dev-search/*" &&
      length(jsondecode(output.client_policy_json).Statement) == 1
    )
    error_message = "client_policy_json must grant only es:ESHttp* on the domain's subresources."
  }

  assert {
    condition = alltrue(flatten([
      for policy in [aws_opensearch_domain.this.access_policies, output.client_policy_json] : [
        for statement in jsondecode(policy).Statement : statement.Action != "*" && statement.Resource != "*" && statement.Action == "es:ESHttp*"
      ]
    ]))
    error_message = "No policy may use a * action or resource; es:ESHttp* is the only wildcard."
  }
}

run "access_principals_listed" {
  command = plan

  variables {
    access = {
      principal_arns = ["arn:aws:iam::111122223333:role/search-writer", "arn:aws:iam::111122223333:role/search-reader"]
    }
  }

  assert {
    condition     = jsondecode(aws_opensearch_domain.this.access_policies).Statement[0].Principal.AWS == ["arn:aws:iam::111122223333:role/search-reader", "arn:aws:iam::111122223333:role/search-writer"]
    error_message = "principal_arns must replace the account root in the access policy."
  }
}

# ---------------------------------------------------------------------------
# Alarms
# ---------------------------------------------------------------------------

run "alarms_on_default_shape" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:ops"
    }
  }

  assert {
    condition = toset(keys(output.alarm_arns)) == toset([
      "cluster_status_red", "cluster_status_yellow", "free_storage_space", "index_writes_blocked", "nodes_minimum",
      "automated_snapshot_failure", "cpu_utilization", "jvm_memory_pressure", "old_gen_jvm_memory_pressure",
      "kms_key_error", "kms_key_inaccessible", "http_5xx_rate", "master_reachable_from_node",
      "threadpool_write_queue", "threadpool_search_queue", "threadpool_search_rejected", "threadpool_write_rejected",
    ])
    error_message = "With create = true the always-created keys and free_storage_space must exist, and no master, warm or cold keys."
  }

  assert {
    condition     = local.alarms["nodes_minimum"].threshold == 2 && local.alarms["cpu_utilization"].dimensions == { ClientId = "111122223333", DomainName = "shop-dev-search" }
    error_message = "nodes_minimum must equal the configured node count; dimensions are ClientId and DomainName."
  }

  assert {
    condition     = local.alarms["http_5xx_rate"].metric_queries["rate"].expression == "100 * m5xx / mreq" && local.alarms["threadpool_search_rejected"].metric_queries["delta"].expression == "DIFF(rejected)"
    error_message = "Metric math alarms must use the documented expressions."
  }
}

run "alarms_all_features_on" {
  command = plan

  variables {
    alarms = {
      create = true
    }
    cluster = {
      dedicated_master = {
        enabled = true
      }
      warm = {
        count                = 2
        type                 = "ultrawarm1.medium.search"
        cold_storage_enabled = true
      }
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(local.alarm_keys) && toset(keys(local.alarm_definitions)) == toset(local.alarm_keys)
    error_message = "With master, warm and cold on, every documented alarm key must be created, and the key list must match the definitions."
  }

  assert {
    condition     = local.alarms["nodes_minimum"].threshold == 7
    error_message = "nodes_minimum must count data, master and warm nodes (2 + 3 + 2)."
  }

  assert {
    condition = (
      aws_opensearch_domain.this.cluster_config[0].warm_enabled &&
      aws_opensearch_domain.this.cluster_config[0].warm_count == 2 &&
      aws_opensearch_domain.this.cluster_config[0].warm_type == "ultrawarm1.medium.search" &&
      aws_opensearch_domain.this.cluster_config[0].cold_storage_options[0].enabled &&
      aws_opensearch_domain.this.cluster_config[0].dedicated_master_type == "m7g.large.search" &&
      aws_opensearch_domain.this.cluster_config[0].dedicated_master_count == 3
    )
    error_message = "Warm, cold storage and the dedicated master must be passed to the domain."
  }
}

run "alarms_disabled_and_thresholds" {
  command = plan

  variables {
    alarms = {
      create     = true
      disabled   = ["cpu_utilization"]
      thresholds = { free_storage_space = 10240 }
    }
  }

  assert {
    condition     = !contains(keys(output.alarm_arns), "cpu_utilization") && local.alarms["free_storage_space"].threshold == 10240
    error_message = "disabled must skip cpu_utilization and thresholds must override free_storage_space."
  }
}

run "alarms_unknown_disabled_key_fails" {
  command = plan

  variables {
    alarms = {
      create   = true
      disabled = ["cpu"]
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_unknown_threshold_key_fails" {
  command = plan

  variables {
    alarms = {
      thresholds = { disk = 1 }
    }
  }

  expect_failures = [var.alarms]
}

run "alarms_sns_topic_not_sns_fails" {
  command = plan

  variables {
    alarms = {
      create        = true
      sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:ops"
    }
  }

  expect_failures = [var.alarms]
}

# ---------------------------------------------------------------------------
# Positive shapes
# ---------------------------------------------------------------------------

run "dev_shape_t3_single_node" {
  command = plan

  variables {
    cluster = {
      instance_type  = "t3.small.search"
      instance_count = 1
    }
    storage = {
      volume_type = "gp2"
      volume_size = 10
    }
    maintenance = {
      auto_tune = {
        enabled = false
      }
    }
  }

  assert {
    condition = (
      aws_opensearch_domain.this.cluster_config[0].instance_type == "t3.small.search" &&
      aws_opensearch_domain.this.cluster_config[0].instance_count == 1 &&
      aws_opensearch_domain.this.ebs_options[0].volume_type == "gp2" &&
      aws_opensearch_domain.this.auto_tune_options[0].desired_state == "DISABLED"
    )
    error_message = "A t3 single-node gp2 dev shape must plan with Auto-Tune disabled."
  }
}

run "production_standby_shape" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 3
      standby                 = true
    }
    cluster = {
      instance_count = 3
      dedicated_master = {
        enabled = true
      }
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    }
  }

  assert {
    condition = (
      aws_opensearch_domain.this.cluster_config[0].multi_az_with_standby_enabled &&
      aws_opensearch_domain.this.cluster_config[0].zone_awareness_enabled &&
      aws_opensearch_domain.this.cluster_config[0].zone_awareness_config[0].availability_zone_count == 3 &&
      aws_opensearch_domain.this.cluster_config[0].dedicated_master_enabled &&
      aws_opensearch_domain.this.cluster_config[0].dedicated_master_count == 3 &&
      length(aws_opensearch_domain.this.vpc_options[0].subnet_ids) == 3
    )
    error_message = "The standby shape must set standby, three zones and three dedicated masters."
  }
}

run "public_endpoint_opt_in_with_source_cidrs" {
  command = plan

  variables {
    network = null
    access = {
      public_endpoint_allowed = true
      source_cidrs            = ["203.0.113.0/24", "2001:db8::/32"]
    }
  }

  assert {
    condition     = length(aws_opensearch_domain.this.vpc_options) == 0 && length(aws_security_group.this) == 0 && output.security_group_id == null
    error_message = "A public domain has no VPC options and no security group."
  }

  assert {
    condition     = jsondecode(aws_opensearch_domain.this.access_policies).Statement[0].Condition.IpAddress["aws:SourceIp"] == ["2001:db8::/32", "203.0.113.0/24"]
    error_message = "source_cidrs must become an aws:SourceIp condition."
  }
}

# Known test gap: permissions_boundary_arn is set but not asserted on the role. A run cannot read
# resources inside a child module (module.cognito_role exposes only its outputs, and the role
# module has no permissions boundary output), so no run asserts the boundary wiring in iam.tf.
# Recorded as a known test gap in the README and CHANGELOG.
run "cognito_creates_role" {
  command = plan

  variables {
    cognito = {
      user_pool_id     = "us-east-1_AbCdEf123"
      identity_pool_id = "us-east-1:0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = length(module.cognito_role) == 1 && module.cognito_role[0].name == "shop-dev-search-cognito"
    error_message = "Cognito must create the role shop-dev-search-cognito."
  }

  assert {
    condition = (
      aws_opensearch_domain.this.cognito_options[0].enabled &&
      aws_opensearch_domain.this.cognito_options[0].user_pool_id == "us-east-1_AbCdEf123" &&
      aws_opensearch_domain.this.cognito_options[0].identity_pool_id == "us-east-1:0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    )
    error_message = "Cognito options must be set on the domain."
  }
}

run "saml_with_open_policy" {
  command = plan

  variables {
    access = {
      open_to_all_principals = true
    }
    saml = {
      idp_entity_id        = "https://idp.example.com/saml"
      idp_metadata_content = "<EntityDescriptor/>"
      master_backend_role  = "search-admins"
    }
  }

  assert {
    condition     = length(aws_opensearch_domain_saml_options.this) == 1 && aws_opensearch_domain_saml_options.this[0].saml_options[0].enabled && aws_opensearch_domain_saml_options.this[0].saml_options[0].idp[0].entity_id == "https://idp.example.com/saml" && aws_opensearch_domain_saml_options.this[0].saml_options[0].session_timeout_minutes == 60
    error_message = "SAML options must be created with the IdP settings."
  }

  assert {
    condition     = jsondecode(aws_opensearch_domain.this.access_policies).Statement[0].Principal.AWS == ["*"] && jsondecode(aws_opensearch_domain.this.access_policies).Statement[0].Action == "es:ESHttp*"
    error_message = "open_to_all_principals must write Principal AWS * with es:ESHttp* only."
  }
}

run "jwt_on_opensearch_3_3" {
  command = plan

  variables {
    engine = {
      version = "OpenSearch_3.3"
    }
    fine_grained_access = {
      master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
      jwt = {
        jwks_url  = "https://idp.example.com/.well-known/jwks.json"
        roles_key = "roles"
      }
    }
  }

  assert {
    condition     = aws_opensearch_domain.this.advanced_security_options[0].jwt_options[0].enabled && aws_opensearch_domain.this.advanced_security_options[0].jwt_options[0].jwks_url == "https://idp.example.com/.well-known/jwks.json"
    error_message = "JWT options must be enabled with the JWKS URL."
  }
}

run "coordinator_nodes" {
  command = plan

  variables {
    cluster = {
      dedicated_master = {
        enabled = true
      }
      coordinator = {
        count = 2
        type  = "m7g.large.search"
      }
    }
  }

  assert {
    condition     = aws_opensearch_domain.this.cluster_config[0].node_options[0].node_type == "coordinator" && aws_opensearch_domain.this.cluster_config[0].node_options[0].node_config[0].count == 2 && aws_opensearch_domain.this.cluster_config[0].node_options[0].node_config[0].enabled
    error_message = "Coordinator nodes must be set through node_options."
  }
}

run "custom_endpoint_and_dualstack" {
  command = plan

  variables {
    endpoint = {
      ip_address_type = "dualstack"
      custom = {
        domain_name     = "search.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
      }
    }
  }

  assert {
    condition = (
      aws_opensearch_domain.this.ip_address_type == "dualstack" &&
      aws_opensearch_domain.this.domain_endpoint_options[0].custom_endpoint_enabled &&
      aws_opensearch_domain.this.domain_endpoint_options[0].custom_endpoint == "search.example.com" &&
      aws_opensearch_domain.this.domain_endpoint_options[0].custom_endpoint_certificate_arn == "arn:aws:acm:us-east-1:111122223333:certificate/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    )
    error_message = "Dual stack and the custom endpoint must be passed to the domain."
  }
}

run "logging_off" {
  command = plan

  variables {
    logging = {
      log_types = []
    }
  }

  assert {
    condition     = length(aws_opensearch_domain.this.log_publishing_options) == 0 && output.log_group_arns == {} && length(module.log_group) == 0
    error_message = "An empty log_types set must create no log groups and publish nothing."
  }
}

run "security_group_rule_per_ingress_id" {
  command = plan

  variables {
    network = {
      vpc_id                     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids                 = ["subnet-0a1b2c3d4e5f60711"]
      ingress_security_group_ids = ["sg-0123456789abcdef0", "sg-0fedcba9876543210"]
    }
  }

  assert {
    condition = length(aws_vpc_security_group_ingress_rule.this) == 2 && alltrue([
      for id, rule in aws_vpc_security_group_ingress_rule.this :
      rule.referenced_security_group_id == id && rule.ip_protocol == "tcp" && rule.from_port == 443 && rule.to_port == 443 && rule.cidr_ipv4 == null
    ])
    error_message = "Each ingress security group must get one TCP 443 rule and no CIDR."
  }
}

run "log_group_producers_scoped_to_domain" {
  command = plan

  assert {
    condition = local.log_producers == {
      opensearch = {
        service         = "es.amazonaws.com"
        source_accounts = ["111122223333"]
        source_arns     = ["arn:aws:es:us-east-1:111122223333:domain/shop-dev-search"]
      }
    }
    error_message = "Log group producers must name es.amazonaws.com scoped to the account and the domain ARN."
  }
}

run "fgac_disabled_explicitly" {
  command = plan

  variables {
    fine_grained_access = {
      enabled = false
    }
    logging = {
      log_types = ["ES_APPLICATION_LOGS"]
    }
  }

  assert {
    condition     = aws_opensearch_domain.this.advanced_security_options[0].enabled == false && length(aws_opensearch_domain.this.advanced_security_options[0].master_user_options) == 0
    error_message = "FGAC can be turned off explicitly, with no master user."
  }
}

run "maintenance_options" {
  command = plan

  variables {
    maintenance = {
      off_peak_start      = "03:30"
      deployment_strategy = "CapacityOptimized"
      auto_tune = {
        enabled             = false
        rollback_on_disable = "NO_ROLLBACK"
      }
    }
  }

  assert {
    condition = (
      aws_opensearch_domain.this.off_peak_window_options[0].off_peak_window[0].window_start_time[0].hours == 3 &&
      aws_opensearch_domain.this.off_peak_window_options[0].off_peak_window[0].window_start_time[0].minutes == 30 &&
      aws_opensearch_domain.this.deployment_strategy_options[0].deployment_strategy == "CapacityOptimized" &&
      aws_opensearch_domain.this.auto_tune_options[0].rollback_on_disable == "NO_ROLLBACK"
    )
    error_message = "Off-peak start, deployment strategy and Auto-Tune rollback must be passed to the domain."
  }
}

run "instance_store_without_ebs" {
  command = plan

  variables {
    cluster = {
      instance_type = "r6gd.large.search"
    }
    storage = {
      ebs_enabled = false
    }
  }

  assert {
    condition     = aws_opensearch_domain.this.ebs_options[0].ebs_enabled == false && aws_opensearch_domain.this.ebs_options[0].volume_size == null && local.alarm_definitions["free_storage_space"].enabled == false
    error_message = "An instance-store family must plan without EBS and without the free storage alarm."
  }
}

# ---------------------------------------------------------------------------
# Negative: identity, tags, KMS
# ---------------------------------------------------------------------------

run "environment_qa_fails" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "application_uppercase_fails" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "application_sg_fails" {
  command = plan

  variables {
    application = "sg"
  }

  expect_failures = [var.application]
}

run "name_underscore_fails" {
  command = plan

  variables {
    name = "search_1"
  }

  expect_failures = [var.name]
}

run "tags_over_46_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "Key${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "tags_aws_prefix_fails" {
  command = plan

  variables {
    tags = { "AWS:owner" = "x" }
  }

  expect_failures = [var.tags]
}

run "tags_bad_characters_fails" {
  command = plan

  variables {
    tags = { "Owner" = "a<b" }
  }

  expect_failures = [var.tags]
}

run "tags_governance_case_variant_fails" {
  command = plan

  variables {
    tags = { "name" = "x" }
  }

  expect_failures = [var.tags]
}

run "kms_key_alias_fails" {
  command = plan

  variables {
    kms_key_arn = "alias/search"
  }

  expect_failures = [var.kms_key_arn]
}

# kms_key_arn = null is rejected by nullable = false before any validation runs ("required
# variable may not be set to null"). Terraform reports that as a hard error, not a checkable
# failure, so expect_failures cannot catch it and a null run would abort this file. The empty
# string is the checkable form of a missing key.
run "kms_key_empty_fails" {
  command = plan

  variables {
    kms_key_arn = ""
  }

  expect_failures = [var.kms_key_arn]
}

run "kms_key_disabled_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_aws_managed_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_asymmetric_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_wrong_usage_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "GENERATE_VERIFY_MAC"
      aws_account_id = "111122223333"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "kms_key_other_account_fails" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = {
      arn            = "arn:aws:kms:us-east-1:444455556666:key/6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "permissions_boundary_not_policy_fails" {
  command = plan

  variables {
    permissions_boundary_arn = "arn:aws:iam::111122223333:role/boundary"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "engine_elasticsearch_fails" {
  command = plan

  variables {
    engine = {
      version = "Elasticsearch_7.10"
    }
  }

  expect_failures = [var.engine]
}

# ---------------------------------------------------------------------------
# Negative: spec section 3.2 rows X1 to X23
# ---------------------------------------------------------------------------

run "x1_m3_data_node_fails" {
  command = plan

  variables {
    cluster = {
      instance_type = "m3.medium.search"
    }
    storage = {
      volume_type = "gp2"
    }
  }

  expect_failures = [var.cluster]
}

run "x1_r3_master_fails" {
  command = plan

  variables {
    cluster = {
      dedicated_master = {
        enabled = true
        type    = "r3.large.search"
      }
    }
  }

  expect_failures = [var.cluster]
}

run "x2_t3_with_auto_tune_fails" {
  command = plan

  variables {
    cluster = {
      instance_type = "t3.small.search"
    }
    storage = {
      volume_type = "gp2"
    }
  }

  expect_failures = [var.cluster]
}

run "x2_t3_with_standby_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 3
      standby                 = true
    }
    cluster = {
      instance_type  = "t3.medium.search"
      instance_count = 3
      dedicated_master = {
        enabled = true
      }
    }
    maintenance = {
      auto_tune = {
        enabled = false
      }
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    }
  }

  expect_failures = [var.ha]
}

# Dedicated master on so X15 passes; only the t3 warm restriction fails.
run "x2_t3_with_warm_fails" {
  command = plan

  variables {
    cluster = {
      instance_type = "t3.medium.search"
      dedicated_master = {
        enabled = true
      }
      warm = {
        count = 2
        type  = "ultrawarm1.medium.search"
      }
    }
    maintenance = {
      auto_tune = {
        enabled = false
      }
    }
  }

  expect_failures = [var.cluster]
}

# Dedicated master on so X15 passes; only the t3 limit of 10 data nodes fails.
run "x2_t3_with_eleven_data_nodes_fails" {
  command = plan

  variables {
    cluster = {
      instance_type  = "t3.medium.search"
      instance_count = 11
      dedicated_master = {
        enabled = true
      }
    }
    maintenance = {
      auto_tune = {
        enabled = false
      }
    }
  }

  expect_failures = [var.cluster]
}

run "x3_fgac_without_master_user_fails" {
  command = plan

  variables {
    fine_grained_access = {}
  }

  expect_failures = [var.fine_grained_access]
}

run "x4_fgac_off_with_audit_logs_fails" {
  command = plan

  variables {
    fine_grained_access = {
      enabled = false
    }
  }

  expect_failures = [var.fine_grained_access]
}

run "x4_fgac_off_with_master_user_fails" {
  command = plan

  variables {
    fine_grained_access = {
      enabled         = false
      master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
    }
    logging = {
      log_types = ["ES_APPLICATION_LOGS"]
    }
  }

  expect_failures = [var.fine_grained_access]
}

run "x5_jwt_without_key_fails" {
  command = plan

  variables {
    fine_grained_access = {
      master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
      jwt             = {}
    }
  }

  expect_failures = [var.fine_grained_access]
}

run "x5_jwks_url_below_3_3_fails" {
  command = plan

  variables {
    engine = {
      version = "OpenSearch_3.1"
    }
    fine_grained_access = {
      master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
      jwt = {
        jwks_url = "https://idp.example.com/.well-known/jwks.json"
      }
    }
  }

  expect_failures = [var.fine_grained_access]
}

run "x5_jwt_below_2_11_fails" {
  command = plan

  variables {
    engine = {
      version = "OpenSearch_2.9"
    }
    fine_grained_access = {
      master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
      jwt = {
        public_key = "-----BEGIN PUBLIC KEY-----\nMIIB\n-----END PUBLIC KEY-----"
      }
    }
  }

  expect_failures = [var.fine_grained_access]
}

run "x6_saml_with_cognito_fails" {
  command = plan

  variables {
    access = {
      open_to_all_principals = true
    }
    cognito = {
      user_pool_id     = "us-east-1_AbCdEf123"
      identity_pool_id = "us-east-1:0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    }
    saml = {
      idp_entity_id        = "https://idp.example.com/saml"
      idp_metadata_content = "<EntityDescriptor/>"
    }
  }

  expect_failures = [var.saml]
}

run "x7_saml_without_open_policy_fails" {
  command = plan

  variables {
    saml = {
      idp_entity_id        = "https://idp.example.com/saml"
      idp_metadata_content = "<EntityDescriptor/>"
    }
  }

  expect_failures = [var.saml]
}

run "x8_no_network_without_public_opt_in_fails" {
  command = plan

  variables {
    network = null
  }

  expect_failures = [var.access]
}

run "x8_public_opt_in_with_network_fails" {
  command = plan

  variables {
    access = {
      public_endpoint_allowed = true
    }
  }

  expect_failures = [var.access]
}

run "x9_source_cidrs_on_vpc_domain_fails" {
  command = plan

  variables {
    access = {
      source_cidrs = ["10.0.0.0/8"]
    }
  }

  expect_failures = [var.access]
}

run "x10_open_policy_with_principals_fails" {
  command = plan

  variables {
    access = {
      open_to_all_principals = true
      principal_arns         = ["arn:aws:iam::111122223333:role/search-reader"]
    }
  }

  expect_failures = [var.access]
}

run "x11_subnet_count_not_zone_count_fails" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712"]
    }
  }

  expect_failures = [var.network]
}

run "x11_subnet_in_other_vpc_fails" {
  command = plan

  override_data {
    target = data.aws_subnet.this["subnet-0a1b2c3d4e5f60711"]
    values = {
      vpc_id            = "vpc-0ffffffffffffffff"
      availability_zone = "us-east-1a"
    }
  }

  expect_failures = [data.aws_subnet.this]
}

run "x11_subnets_in_one_zone_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 2
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60714"]
    }
  }

  expect_failures = [aws_opensearch_domain.this]
}

run "x12_standby_two_zones_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 2
      standby                 = true
    }
    cluster = {
      instance_count = 3
      dedicated_master = {
        enabled = true
      }
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712"]
    }
  }

  expect_failures = [var.ha]
}

run "x12_standby_without_master_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 3
      standby                 = true
    }
    cluster = {
      instance_count = 3
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    }
  }

  expect_failures = [var.ha]
}

# Five dedicated masters pass X14 (at least 3, not 4) but standby needs exactly 3.
run "x12_standby_with_five_masters_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 3
      standby                 = true
    }
    cluster = {
      instance_count = 3
      dedicated_master = {
        enabled = true
        count   = 5
      }
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    }
  }

  expect_failures = [var.ha]
}

run "x12_standby_with_gp2_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 3
      standby                 = true
    }
    cluster = {
      instance_type  = "r6g.large.search"
      instance_count = 3
      dedicated_master = {
        enabled = true
        type    = "m6g.large.search"
      }
    }
    storage = {
      volume_type = "gp2"
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    }
  }

  expect_failures = [var.ha]
}

run "x12_standby_with_auto_tune_off_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 3
      standby                 = true
    }
    cluster = {
      instance_count = 3
      dedicated_master = {
        enabled = true
      }
    }
    maintenance = {
      auto_tune = {
        enabled = false
      }
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    }
  }

  expect_failures = [var.ha]
}

run "x12_standby_warm_not_multiple_of_3_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 3
      standby                 = true
    }
    cluster = {
      instance_count = 3
      dedicated_master = {
        enabled = true
      }
      warm = {
        count = 2
        type  = "ultrawarm1.medium.search"
      }
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    }
  }

  expect_failures = [var.ha]
}

run "x13_standby_data_nodes_not_multiple_of_3_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 3
      standby                 = true
    }
    cluster = {
      instance_count = 4
      dedicated_master = {
        enabled = true
      }
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    }
  }

  expect_failures = [var.ha]
}

run "x14_master_count_4_fails" {
  command = plan

  variables {
    cluster = {
      dedicated_master = {
        enabled = true
        count   = 4
      }
    }
  }

  expect_failures = [var.cluster]
}

run "x14_master_count_2_fails" {
  command = plan

  variables {
    cluster = {
      dedicated_master = {
        enabled = true
        count   = 2
      }
    }
  }

  expect_failures = [var.cluster]
}

run "x15_warm_without_master_fails" {
  command = plan

  variables {
    cluster = {
      warm = {
        count = 2
        type  = "ultrawarm1.medium.search"
      }
    }
  }

  expect_failures = [var.cluster]
}

run "x15_coordinator_without_master_fails" {
  command = plan

  variables {
    cluster = {
      coordinator = {
        count = 1
        type  = "m7g.large.search"
      }
    }
  }

  expect_failures = [var.cluster]
}

run "x15_eleven_data_nodes_without_master_fails" {
  command = plan

  variables {
    cluster = {
      instance_count = 11
    }
  }

  expect_failures = [var.cluster]
}

run "x16_fewer_nodes_than_zones_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 3
    }
    cluster = {
      instance_count = 2
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    }
  }

  expect_failures = [var.ha]
}

run "x17_gp3_throughput_below_125_fails" {
  command = plan

  variables {
    storage = {
      throughput = 100
    }
  }

  expect_failures = [var.storage]
}

run "x17_iops_with_gp2_fails" {
  command = plan

  variables {
    cluster = {
      instance_type = "r6g.large.search"
    }
    storage = {
      volume_type = "gp2"
      iops        = 3000
    }
  }

  expect_failures = [var.storage]
}

run "x17_io1_without_iops_fails" {
  command = plan

  variables {
    cluster = {
      instance_type = "r6g.large.search"
    }
    storage = {
      volume_type = "io1"
    }
  }

  expect_failures = [var.storage]
}

run "x17_throughput_with_gp2_fails" {
  command = plan

  variables {
    cluster = {
      instance_type = "r6g.large.search"
    }
    storage = {
      volume_type = "gp2"
      throughput  = 250
    }
  }

  expect_failures = [var.storage]
}

run "x17_ebs_volume_size_zero_fails" {
  command = plan

  variables {
    storage = {
      volume_size = 0
    }
  }

  expect_failures = [var.storage]
}

run "x17_ebs_on_instance_store_family_fails" {
  command = plan

  variables {
    cluster = {
      instance_type = "i4i.large.search"
    }
  }

  expect_failures = [var.storage]
}

run "x17_gp2_on_gp3_only_family_fails" {
  command = plan

  variables {
    storage = {
      volume_type = "gp2"
    }
  }

  expect_failures = [var.storage]
}

# r7gd is Graviton3 and listed as gp3-only on the supported instance types page.
run "x17_gp2_on_r7gd_fails" {
  command = plan

  variables {
    cluster = {
      instance_type = "r7gd.large.search"
    }
    storage = {
      volume_type = "gp2"
    }
  }

  expect_failures = [var.storage]
}

run "x18_certificate_in_other_account_fails" {
  command = plan

  variables {
    endpoint = {
      custom = {
        domain_name     = "search.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:444455556666:certificate/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
      }
    }
  }

  expect_failures = [aws_opensearch_domain.this]
}

run "x19_tls_1_0_policy_fails" {
  command = plan

  variables {
    endpoint = {
      tls_security_policy = "Policy-Min-TLS-1-0-2019-07"
    }
  }

  expect_failures = [var.endpoint]
}

run "x20_rollback_while_auto_tune_enabled_fails" {
  command = plan

  variables {
    maintenance = {
      auto_tune = {
        rollback_on_disable = "NO_ROLLBACK"
      }
    }
  }

  expect_failures = [var.maintenance]
}

run "x20_default_rollback_fails" {
  command = plan

  variables {
    maintenance = {
      auto_tune = {
        enabled             = false
        rollback_on_disable = "DEFAULT_ROLLBACK"
      }
    }
  }

  expect_failures = [var.maintenance]
}

run "x21_invalid_log_type_fails" {
  command = plan

  variables {
    logging = {
      log_types = ["ES_APPLICATION_LOGS", "SLOW_LOGS"]
    }
  }

  expect_failures = [var.logging]
}

run "x22_identity_pool_id_without_region_fails" {
  command = plan

  variables {
    cognito = {
      user_pool_id     = "us-east-1_AbCdEf123"
      identity_pool_id = "0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    }
  }

  expect_failures = [var.cognito]
}

# X22 positive: four-letter Region prefixes (eusc-de-east-1) and multi-part ones (us-gov-west-1).
run "x22_identity_pool_id_eusc_region_accepted" {
  command = plan

  variables {
    cognito = {
      user_pool_id     = "eusc-de-east-1_AbCdEf123"
      identity_pool_id = "eusc-de-east-1:0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    }
  }

  assert {
    condition     = aws_opensearch_domain.this.cognito_options[0].identity_pool_id == "eusc-de-east-1:0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    error_message = "An identity pool ID with the eusc-de-east-1 Region prefix must be accepted and passed to the domain."
  }
}

run "x22_identity_pool_id_us_gov_region_accepted" {
  command = plan

  variables {
    cognito = {
      user_pool_id     = "us-gov-west-1_AbCdEf123"
      identity_pool_id = "us-gov-west-1:0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    }
  }

  assert {
    condition     = aws_opensearch_domain.this.cognito_options[0].identity_pool_id == "us-gov-west-1:0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    error_message = "An identity pool ID with the us-gov-west-1 Region prefix must be accepted and passed to the domain."
  }
}

run "x23_access_policy_over_100_kib_fails" {
  command = plan

  variables {
    access = {
      principal_arns = [for index in range(1000) : format("arn:aws:iam::111122223333:role/search-client-%04d-with-a-long-descriptive-name-for-the-policy-size-test", index)]
    }
  }

  expect_failures = [aws_opensearch_domain.this]
}

# ---------------------------------------------------------------------------
# Negative: input formats
# ---------------------------------------------------------------------------

run "cluster_bad_instance_type_fails" {
  command = plan

  variables {
    cluster = {
      instance_type = "r7g.large"
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_bad_warm_type_fails" {
  command = plan

  variables {
    cluster = {
      dedicated_master = {
        enabled = true
      }
      warm = {
        count = 2
        type  = "r7g.large.search"
      }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_warm_count_1_fails" {
  command = plan

  variables {
    cluster = {
      dedicated_master = {
        enabled = true
      }
      warm = {
        count = 1
        type  = "ultrawarm1.medium.search"
      }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_coordinator_count_0_fails" {
  command = plan

  variables {
    cluster = {
      dedicated_master = {
        enabled = true
      }
      coordinator = {
        count = 0
        type  = "m7g.large.search"
      }
    }
  }

  expect_failures = [var.cluster]
}

run "cluster_fractional_instance_count_fails" {
  command = plan

  variables {
    cluster = {
      instance_count = 1.5
    }
  }

  expect_failures = [var.cluster]
}

run "ha_four_zones_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 4
    }
    cluster = {
      instance_count = 4
    }
    network = null
    access = {
      public_endpoint_allowed = true
    }
  }

  expect_failures = [var.ha]
}

run "storage_bad_volume_type_fails" {
  command = plan

  variables {
    storage = {
      volume_type = "st1"
    }
  }

  expect_failures = [var.storage]
}

run "network_bad_vpc_id_fails" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-123"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711"]
    }
  }

  expect_failures = [var.network]
}

run "network_bad_subnet_id_fails" {
  command = plan

  variables {
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-xyz"]
    }
  }

  expect_failures = [var.network]
}

run "network_duplicate_subnets_fails" {
  command = plan

  variables {
    ha = {
      availability_zone_count = 2
    }
    network = {
      vpc_id     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60711"]
    }
  }

  expect_failures = [var.network]
}

run "network_bad_security_group_id_fails" {
  command = plan

  variables {
    network = {
      vpc_id                     = "vpc-0a1b2c3d4e5f60718"
      subnet_ids                 = ["subnet-0a1b2c3d4e5f60711"]
      ingress_security_group_ids = ["sg-12"]
    }
  }

  expect_failures = [var.network]
}

run "access_bad_principal_fails" {
  command = plan

  variables {
    access = {
      principal_arns = ["arn:aws:sts::111122223333:assumed-role/x/y"]
    }
  }

  expect_failures = [var.access]
}

run "access_bad_cidr_fails" {
  command = plan

  variables {
    network = null
    access = {
      public_endpoint_allowed = true
      source_cidrs            = ["203.0.113.0/33"]
    }
  }

  expect_failures = [var.access]
}

run "fgac_bad_master_user_arn_fails" {
  command = plan

  variables {
    fine_grained_access = {
      master_user_arn = "arn:aws:iam::111122223333:group/admins"
    }
  }

  expect_failures = [var.fine_grained_access]
}

run "fgac_jwt_roles_key_too_long_fails" {
  command = plan

  variables {
    engine = {
      version = "OpenSearch_3.3"
    }
    fine_grained_access = {
      master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
      jwt = {
        public_key = "-----BEGIN PUBLIC KEY-----\nMIIB\n-----END PUBLIC KEY-----"
        roles_key  = "r${join("", [for index in range(64) : "x"])}"
      }
    }
  }

  expect_failures = [var.fine_grained_access]
}

run "cognito_bad_user_pool_fails" {
  command = plan

  variables {
    cognito = {
      user_pool_id     = "pool"
      identity_pool_id = "us-east-1:0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    }
  }

  expect_failures = [var.cognito]
}

run "saml_entity_id_not_url_fails" {
  command = plan

  variables {
    access = {
      open_to_all_principals = true
    }
    saml = {
      idp_entity_id        = "idp-entity"
      idp_metadata_content = "<EntityDescriptor/>"
    }
  }

  expect_failures = [var.saml]
}

run "saml_session_timeout_out_of_range_fails" {
  command = plan

  variables {
    access = {
      open_to_all_principals = true
    }
    saml = {
      idp_entity_id           = "https://idp.example.com/saml"
      idp_metadata_content    = "<EntityDescriptor/>"
      session_timeout_minutes = 1441
    }
  }

  expect_failures = [var.saml]
}

run "endpoint_bad_ip_address_type_fails" {
  command = plan

  variables {
    endpoint = {
      ip_address_type = "ipv6"
    }
  }

  expect_failures = [var.endpoint]
}

run "endpoint_bad_custom_domain_fails" {
  command = plan

  variables {
    endpoint = {
      custom = {
        domain_name     = "-search.example.com"
        certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
      }
    }
  }

  expect_failures = [var.endpoint]
}

run "maintenance_bad_off_peak_start_fails" {
  command = plan

  variables {
    maintenance = {
      off_peak_start = "24:00"
    }
  }

  expect_failures = [var.maintenance]
}

run "maintenance_bad_deployment_strategy_fails" {
  command = plan

  variables {
    maintenance = {
      deployment_strategy = "BlueGreen"
    }
  }

  expect_failures = [var.maintenance]
}

run "logging_bad_retention_fails" {
  command = plan

  variables {
    logging = {
      retention_in_days = 10
    }
  }

  expect_failures = [var.logging]
}

# ---------------------------------------------------------------------------
# Apply under the mock: outputs
# ---------------------------------------------------------------------------

run "apply_outputs" {
  command = apply

  variables {
    endpoint = {
      ip_address_type = "dualstack"
    }
    cognito = {
      user_pool_id     = "us-east-1_AbCdEf123"
      identity_pool_id = "us-east-1:0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    }
    alarms = {
      create = true
    }
  }

  assert {
    condition = (
      output.id == "111122223333/shop-dev-search" &&
      output.arn == "arn:aws:es:us-east-1:111122223333:domain/shop-dev-search" &&
      output.name == "shop-dev-search" &&
      output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/6f1c2b3a-4d5e-4f60-8a1b-2c3d4e5f6a7b"
    )
    error_message = "id, arn, name and kms_key_arn must come from the domain and the key."
  }

  assert {
    condition = (
      output.endpoint == "vpc-shop-dev-search-abc123.us-east-1.es.amazonaws.com" &&
      output.endpoint_v2 == "vpc-shop-dev-search-abc123.us-east-1.on.aws" &&
      output.dashboard_endpoint == "vpc-shop-dev-search-abc123.us-east-1.es.amazonaws.com/_dashboards" &&
      output.dashboard_endpoint_v2 == "vpc-shop-dev-search-abc123.us-east-1.on.aws/_dashboards"
    )
    error_message = "Endpoints must be exported; v2 endpoints with dualstack."
  }

  assert {
    condition     = output.security_group_id == "sg-0f0e0d0c0b0a09080" && output.role_arn == "arn:aws:iam::111122223333:role/shop-dev-search-cognito"
    error_message = "security_group_id and role_arn must be set for a VPC domain with Cognito."
  }

  assert {
    condition     = length(aws_security_group.this[0].ingress) == 0 && length(aws_security_group.this[0].egress) == 0
    error_message = "The security group must have no inline ingress or egress rules."
  }

  assert {
    condition     = toset(keys(output.log_group_arns)) == toset(["ES_APPLICATION_LOGS", "AUDIT_LOGS"]) && alltrue([for arn in values(output.log_group_arns) : startswith(arn, "arn:aws:logs:")])
    error_message = "log_group_arns must map each log type to its log group ARN."
  }

  assert {
    condition     = length(output.alarm_arns) == 17 && alltrue([for arn in values(output.alarm_arns) : startswith(arn, "arn:aws:cloudwatch:")])
    error_message = "alarm_arns must map each created alarm key to its ARN."
  }
}
