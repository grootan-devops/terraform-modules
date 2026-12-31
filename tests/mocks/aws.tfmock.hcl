mock_data "archive_file" {
  defaults = {
    output_path = "./starter.zip"
  }
}

mock_data "aws_ami" {
  defaults = {
    architecture          = "arm64"
    block_device_mappings = []
    id                    = "ami-0aaaaaaaaaaaaaaa1"
    image_id              = "ami-0123456789abcdef0"
    platform_details      = "Linux/UNIX"
    root_device_name      = "/dev/xvda"
    root_device_type      = "ebs"
    state                 = "available"
  }
}

mock_data "aws_arcregionswitch_route53_health_checks" {
  defaults = {
    health_checks = [{ health_check_id = "check-us", hosted_zone_id = "Z0123456789", record_name = "app.example.com.", region = "eu-west-1", status = "healthy" }]
  }
}

mock_data "aws_availability_zones" {
  defaults = {
    names    = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    zone_ids = ["use1-az1", "use1-az2", "use1-az3", "use1-az4"]
  }
}

mock_data "aws_bedrock_foundation_model_agreement_offers" {
  defaults = {
    offers = [{ offer_id = "offer-first", offer_token = "first", term_details = [] }]
  }
}

mock_data "aws_caller_identity" {
  defaults = {
    account_id = "111122223333"
    arn        = "arn:aws:iam::111122223333:role/test"
    id         = "111122223333"
    user_id    = "AROAEXAMPLEID:terraform"
  }
}

mock_data "aws_cloudcontrolapi_resource" {
  defaults = {
    properties = "{\"DkimDNSTokenName1\":\"one._domainkey.shop.example.com\",\"DkimDNSTokenName2\":\"two._domainkey.shop.example.com\",\"DkimDNSTokenName3\":\"three._domainkey.shop.example.com\",\"DkimDNSTokenValue1\":\"one.dkim.eu-west-1.amazonses.com\",\"DkimDNSTokenValue2\":\"two.dkim.eu-west-1.amazonses.com\",\"DkimDNSTokenValue3\":\"three.dkim.eu-west-1.amazonses.com\"}"
  }
}

mock_data "aws_ec2_instance_type" {
  defaults = {
    ebs_encryption_support      = "supported"
    supported_architectures     = ["arm64"]
    supported_root_device_types = ["ebs"]
    supported_usages_classes    = ["on-demand", "spot"]
  }
}

mock_data "aws_ec2_managed_prefix_list" {
  defaults = {
    id = "pl-0123456789abcdef0"
  }
}

mock_data "aws_ec2_transit_gateway_vpn_attachment" {
  defaults = {
    id = "tgw-attach-0123456789abcdef0"
  }
}

mock_data "aws_eip" {
  defaults = {
    public_ip = "203.0.113.9"
  }
}

mock_data "aws_eks_addon_version" {
  defaults = {
    version = "v1.0.0-eksbuild.1"
  }
}

mock_data "aws_eks_cluster" {
  defaults = {
    access_config = [{ authentication_mode = "API", bootstrap_cluster_creator_admin_permissions = false }]
    version       = "1.35"
  }
}

mock_data "aws_eks_cluster_versions" {
  defaults = {
    cluster_versions = [{ cluster_version = "1.36", version_status = "STANDARD_SUPPORT", cluster_type = "eks", default_platform_version = "eks.1", default_version = false, end_of_extended_support_date = "", end_of_standard_support_date = "", kubernetes_patch_version = "1.36.1", release_date = "" }]
  }
}

mock_data "aws_iam_policy_document" {
  defaults = {
    json = "{\"Statement\":[{\"Action\":\"s3:GetObject\",\"Effect\":\"Allow\",\"Resource\":\"arn:aws:s3:::example/*\",\"Sid\":\"Example\"}],\"Version\":\"2012-10-17\"}"
  }
}

mock_data "aws_identitystore_group" {
  defaults = {
    group_id = "33333333-3333-3333-3333-333333333333"
  }
}

mock_data "aws_identitystore_user" {
  defaults = {
    user_id = "44444444-4444-4444-4444-444444444444"
  }
}

mock_data "aws_kms_key" {
  defaults = {
    arn                      = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    aws_account_id           = "111122223333"
    customer_master_key_spec = "SYMMETRIC_DEFAULT"
    enabled                  = true
    id                       = "11111111-1111-4111-8111-111111111111"
    key_manager              = "CUSTOMER"
    key_spec                 = "SYMMETRIC_DEFAULT"
    key_state                = "Enabled"
    key_usage                = "ENCRYPT_DECRYPT"
    multi_region             = false
    origin                   = "AWS_KMS"
  }
}

mock_data "aws_lakeformation_data_lake_settings" {
  defaults = {
    admins           = ["arn:aws:iam::111122223333:role/terraform"]
    read_only_admins = ["arn:aws:iam::111122223333:role/auditor"]
    parameters       = { CROSS_ACCOUNT_VERSION = "4" }
  }
}

mock_data "aws_opensearchserverless_collection_group" {
  defaults = {
    capacity_limits = [{ max_indexing_capacity_in_ocu = 16, max_search_capacity_in_ocu = 32, min_indexing_capacity_in_ocu = 0, min_search_capacity_in_ocu = 0 }]
    generation      = "NEXTGEN"
    id              = "shared1"
  }
}

mock_data "aws_organizations_organization" {
  defaults = {
    roots                = [{ id = "r-ab12", arn = "arn:aws:organizations::111122223333:root/o-a1b2c3d4e5/r-ab12", name = "Root", policy_types = [] }]
    arn                  = "arn:aws:organizations::111122223333:organization/o-existing000"
    id                   = "o-existing000"
    master_account_email = "aws@example.com"
    master_account_id    = "111122223333"
    name                 = "Root"
    status               = "ENABLED"
  }
}

mock_data "aws_partition" {
  defaults = {
    dns_suffix         = "amazonaws.com"
    partition          = "aws"
    reverse_dns_prefix = "com.amazonaws"
  }
}

mock_data "aws_rds_clusters" {
  defaults = {
    cluster_identifiers = []
  }
}

mock_data "aws_region" {
  defaults = {
    description = "Europe (Ireland)"
    endpoint    = "ec2.eu-west-1.amazonaws.com"
    name        = "eu-west-1"
    region      = "eu-west-1"
  }
}

mock_data "aws_ssm_parameter" {
  defaults = {
    insecure_value = "ami-0aaaaaaaaaaaaaaa1"
    type           = "String"
    value          = "ami-0123456789abcdef0"
  }
}

mock_data "aws_ssoadmin_permission_set" {
  defaults = {
    arn = "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-existing000000"
  }
}

mock_data "aws_subnet" {
  defaults = {
    availability_zone       = "eu-west-1a"
    map_public_ip_on_launch = false
    vpc_id                  = "vpc-0a1b2c3d"
  }
}

mock_data "aws_synthetics_runtime_version" {
  defaults = {
    version_name = "syn-nodejs-playwright-9.0"
  }
}

mock_data "aws_vpc_endpoint_service" {
  defaults = {
    private_dns_name              = "ssm.eu-west-1.amazonaws.com"
    service_name                  = "com.amazonaws.eu-west-1.mocked"
    vpc_endpoint_policy_supported = true
  }
}

mock_resource "aws_acm_certificate" {
  defaults = {
    arn = "arn:aws:acm:eu-west-1:111122223333:certificate/mocked"
    domain_validation_options = [
      { domain_name = "example.com", resource_record_name = "_a.example.com.", resource_record_type = "CNAME", resource_record_value = "_a.acm-validations.aws." },
      { domain_name = "*.example.com", resource_record_name = "_a.example.com.", resource_record_type = "CNAME", resource_record_value = "_a.acm-validations.aws." },
      { domain_name = "www.example.net", resource_record_name = "_b.www.example.net.", resource_record_type = "CNAME", resource_record_value = "_b.acm-validations.aws." },
    ]
  }
}

mock_resource "aws_amplify_app" {
  defaults = {
    arn            = "arn:aws:amplify:eu-west-1:111122223333:apps/d1abc"
    default_domain = "d1abc.amplifyapp.com"
    id             = "d1abc"
  }
}

mock_resource "aws_api_gateway_client_certificate" {
  defaults = {
    id                      = "cert12"
    pem_encoded_certificate = "public-pem"
  }
}

mock_resource "aws_api_gateway_domain_name" {
  defaults = {
    arn                    = "arn:aws:apigateway:eu-west-1::/domainnames/api.example.com"
    cloudfront_domain_name = "d-edge.cloudfront.net"
    cloudfront_zone_id     = "Z2EDGE"
    domain_name_id         = "dom123"
    regional_domain_name   = "d-regional.execute-api.eu-west-1.amazonaws.com"
    regional_zone_id       = "Z1REGIONAL"
  }
}

mock_resource "aws_api_gateway_rest_api" {
  defaults = {
    arn           = "arn:aws:apigateway:eu-west-1::/restapis/a1b2c3d4e5"
    execution_arn = "arn:aws:execute-api:eu-west-1:111122223333:a1b2c3d4e5"
    id            = "a1b2c3d4e5"
  }
}

mock_resource "aws_api_gateway_stage" {
  defaults = {
    arn        = "arn:aws:apigateway:eu-west-1::/restapis/a1b2c3d4e5/stages/live"
    invoke_url = "https://a1b2c3d4e5.execute-api.eu-west-1.amazonaws.com/live"
  }
}

mock_resource "aws_api_gateway_usage_plan" {
  defaults = {
    id = "plan12"
  }
}

mock_resource "aws_apigatewayv2_api" {
  defaults = {
    arn           = "arn:aws:apigateway:eu-west-1::/apis/a1b2c3d4e5"
    execution_arn = "arn:aws:execute-api:eu-west-1:111122223333:a1b2c3d4e5"
    id            = "a1b2c3d4e5"
  }
}

mock_resource "aws_apigatewayv2_authorizer" {
  defaults = {
    id = "auth01"
  }
}

mock_resource "aws_apigatewayv2_domain_name" {
  defaults = {
    hosted_zone_id     = "Z0123456789ABCDEFGHIJ"
    id                 = "api.example.com"
    target_domain_name = "d-mocked.execute-api.eu-west-1.amazonaws.com"
  }
}

mock_resource "aws_apigatewayv2_integration" {
  defaults = {
    id = "int01"
  }
}

mock_resource "aws_apigatewayv2_route" {
  defaults = {
    id = "route01"
  }
}

mock_resource "aws_apigatewayv2_stage" {
  defaults = {
    execution_arn = "arn:aws:execute-api:eu-west-1:111122223333:a1b2c3d4e5/live"
    id            = "live"
    invoke_url    = "https://a1b2c3d4e5.execute-api.eu-west-1.amazonaws.com/"
  }
}

mock_resource "aws_apigatewayv2_vpc_link" {
  defaults = {
    id = "vlink01"
  }
}

mock_resource "aws_appconfig_application" {
  defaults = {
    arn = "arn:aws:appconfig:eu-west-1:111122223333:application/app1234"
    id  = "app1234"
  }
}

mock_resource "aws_appconfig_configuration_profile" {
  defaults = {
    arn                      = "arn:aws:appconfig:eu-west-1:111122223333:application/app1234/configurationprofile/pro1234"
    configuration_profile_id = "pro1234"
  }
}

mock_resource "aws_appconfig_deployment_strategy" {
  defaults = {
    arn = "arn:aws:appconfig:eu-west-1:111122223333:deploymentstrategy/str1234"
    id  = "str1234"
  }
}

mock_resource "aws_appconfig_environment" {
  defaults = {
    arn            = "arn:aws:appconfig:eu-west-1:111122223333:application/app1234/environment/env1234"
    environment_id = "env1234"
  }
}

mock_resource "aws_appconfig_extension" {
  defaults = {
    arn = "arn:aws:appconfig:eu-west-1:111122223333:extension/ext1234/1"
  }
}

mock_resource "aws_appconfig_hosted_configuration_version" {
  defaults = {
    version_number = 7
  }
}

mock_resource "aws_appsync_api" {
  defaults = {
    HTTP     = "abc.appsync-api.eu-west-1.amazonaws.com"
    REALTIME = "abc.appsync-realtime-api.eu-west-1.amazonaws.com"
    api_arn  = "arn:aws:appsync:eu-west-1:111122223333:apis/abc123"
    api_id   = "abc123"
  }
}

mock_resource "aws_appsync_domain_name" {
  defaults = {
    appsync_domain_name = "d111111abcdef8.cloudfront.net"
    hosted_zone_id      = "Z2FDTNDATAQYW2"
  }
}

mock_resource "aws_appsync_function" {
  defaults = {
    function_id = "fn1"
  }
}

mock_resource "aws_appsync_graphql_api" {
  defaults = {
    GRAPHQL  = "https://abc.appsync-api.eu-west-1.amazonaws.com/graphql"
    REALTIME = "wss://abc.appsync-realtime-api.eu-west-1.amazonaws.com/graphql"
    arn      = "arn:aws:appsync:eu-west-1:111122223333:apis/abc123"
    id       = "abc123"
  }
}

mock_resource "aws_arcregionswitch_plan" {
  defaults = {
    arn = "arn:aws:arc-region-switch::111122223333:plan/shop-dev-dr-shop:0123ab"
  }
}

mock_resource "aws_athena_data_catalog" {
  defaults = {
    arn = "arn:aws:athena:eu-west-1:111122223333:datacatalog/mocked"
  }
}

mock_resource "aws_athena_workgroup" {
  defaults = {
    arn = "arn:aws:athena:eu-west-1:111122223333:workgroup/shop-dev-orders"
  }
}

mock_resource "aws_autoscaling_group" {
  defaults = {
    arn = "arn:aws:autoscaling:eu-west-1:111122223333:autoScalingGroup:1:autoScalingGroupName/shop-prod-web"
    id  = "orders-dev-web"
  }
}

mock_resource "aws_backup_framework" {
  defaults = {
    arn = "arn:aws:backup:eu-west-1:111122223333:framework:mocked"
  }
}

mock_resource "aws_backup_logically_air_gapped_vault" {
  defaults = {
    arn = "arn:aws:backup:eu-west-1:111122223333:backup-vault:air"
  }
}

mock_resource "aws_backup_plan" {
  defaults = {
    arn = "arn:aws:backup:eu-west-1:111122223333:backup-plan:plan-0123"
    id  = "plan-0123"
  }
}

mock_resource "aws_backup_selection" {
  defaults = {
    id = "selection"
  }
}

mock_resource "aws_backup_vault" {
  defaults = {
    arn = "arn:aws:backup:eu-west-1:111122223333:backup-vault:mocked"
  }
}

mock_resource "aws_batch_compute_environment" {
  defaults = {
    arn = "arn:aws:batch:eu-west-1:111122223333:compute-environment/mocked"
  }
}

mock_resource "aws_batch_job_definition" {
  defaults = {
    arn        = "arn:aws:batch:eu-west-1:111122223333:job-definition/mocked:3"
    arn_prefix = "arn:aws:batch:eu-west-1:111122223333:job-definition/mocked"
  }
}

mock_resource "aws_batch_job_queue" {
  defaults = {
    arn = "arn:aws:batch:eu-west-1:111122223333:job-queue/mocked"
  }
}

mock_resource "aws_batch_scheduling_policy" {
  defaults = {
    arn = "arn:aws:batch:eu-west-1:111122223333:scheduling-policy/mocked"
  }
}

mock_resource "aws_bedrock_guardrail" {
  defaults = {
    guardrail_arn = "arn:aws:bedrock:eu-west-1:111122223333:guardrail/a1b2c3d4e5"
    guardrail_id  = "a1b2c3d4e5f6"
    version       = "DRAFT"
  }
}

mock_resource "aws_bedrock_guardrail_version" {
  defaults = {
    version = "1"
  }
}

mock_resource "aws_bedrock_inference_profile" {
  defaults = {
    arn    = "arn:aws:bedrock:eu-west-1:111122223333:application-inference-profile/a1b2c3d4e5f6"
    models = [{ model_arn = "arn:aws:bedrock:eu-west-1::foundation-model/amazon.nova-2-lite-v1:0" }, { model_arn = "arn:aws:bedrock:eu-west-1::foundation-model/amazon.nova-2-lite-v1:0" }]
  }
}

mock_resource "aws_bedrockagent_knowledge_base" {
  defaults = {
    arn = "arn:aws:bedrock:eu-west-1:111122223333:knowledge-base/KB12345678"
    id  = "KB12345678"
  }
}

mock_resource "aws_bedrockagentcore_agent_runtime" {
  defaults = {
    agent_runtime_arn = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5"
    agent_runtime_id  = "shop_prod_support-a1b2c3d4e5"
  }
}

mock_resource "aws_bedrockagentcore_agent_runtime_endpoint" {
  defaults = {
    agent_runtime_endpoint_arn = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:runtime/shop_prod_support-a1b2c3d4e5/runtime-endpoint/live"
  }
}

mock_resource "aws_bedrockagentcore_api_key_credential_provider" {
  defaults = {
    credential_provider_arn = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:token-vault/default/apikeycredentialprovider/shop-prod-support-docs"
  }
}

mock_resource "aws_bedrockagentcore_browser" {
  defaults = {
    browser_arn = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:browser-custom/shop_prod_support-a1b2c3d4e5"
  }
}

mock_resource "aws_bedrockagentcore_code_interpreter" {
  defaults = {
    code_interpreter_arn = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:code-interpreter-custom/shop_prod_support-a1b2c3d4e5"
  }
}

mock_resource "aws_bedrockagentcore_evaluator" {
  defaults = {
    evaluator_id = "shop_prod_support_polite-a1b2c3d4e5"
  }
}

mock_resource "aws_bedrockagentcore_gateway" {
  defaults = {
    gateway_arn = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:gateway/shop-prod-support-a1b2c3d4e5"
    gateway_id  = "shop-prod-support-a1b2c3d4e5"
    gateway_url = "https://shop-prod-support-a1b2c3d4e5.gateway.bedrock-agentcore.eu-west-1.amazonaws.com/mcp"
  }
}

mock_resource "aws_bedrockagentcore_gateway_target" {
  defaults = {
    target_id = "TARGET1234"
  }
}

mock_resource "aws_bedrockagentcore_harness" {
  defaults = {
    agent_runtime_arn        = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:runtime/harness_shop_prod_support-f6g7h8i9j0"
    agent_runtime_id         = "harness_shop_prod_support-f6g7h8i9j0"
    agent_runtime_name       = "harness_shop_prod_support"
    arn                      = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:harness/shop_prod_support-a1b2c3d4e5"
    filesystem_configuration = []
    harness_id               = "shop_prod_support-a1b2c3d4e5"
    lifecycle_configuration  = []
    network_configuration    = []
  }
}

mock_resource "aws_bedrockagentcore_memory" {
  defaults = {
    arn = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:memory/shop_prod_support-a1b2c3d4e5"
    id  = "shop_prod_support-a1b2c3d4e5"
  }
}

mock_resource "aws_bedrockagentcore_memory_strategy" {
  defaults = {
    memory_strategy_id = "facts-a1b2c3d4e5"
  }
}

mock_resource "aws_bedrockagentcore_oauth2_credential_provider" {
  defaults = {
    credential_provider_arn = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:token-vault/default/oauth2credentialprovider/mocked"
  }
}

mock_resource "aws_bedrockagentcore_policy_engine" {
  defaults = {
    policy_engine_arn = "arn:aws:bedrock-agentcore:eu-west-1:111122223333:policy-engine/shop_prod_tools_mocked-a1b2c3d4e5"
    policy_engine_id  = "shop_prod_tools_mocked-a1b2c3d4e5"
  }
}

mock_resource "aws_cloudcontrolapi_resource" {
  defaults = {
    id         = "/shop/dev/api/port"
    properties = "{\"HubV2Arn\":\"arn:aws:securityhub:eu-west-1:111122223333:hubv2/1\"}"
  }
}

mock_resource "aws_cloudformation_stack" {
  defaults = {
    id = "arn:aws:cloudformation:eu-west-1:111122223333:stack/x/1"
    outputs = {
      Arn             = "arn:aws:ec2:eu-west-1:111122223333:vpn-connection/vpn-0123456789abcdef0"
      BusArn          = "arn:aws:events:eu-west-1:111122223333:event-bus/rest-sbx"
      FunctionArn     = "arn:aws:lambda:eu-west-1:111122223333:function:sbx"
      HealthCheckId   = "11111111-1111-4111-8111-111111111111"
      Id              = "vpn-0123456789abcdef0"
      Issuer          = "https://cognito-idp.eu-west-1.amazonaws.com/us-east-1_AbC"
      KeyId           = "a1b2c3d4e5"
      PoolArn         = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/us-east-1_AbC"
      QueueArn        = "arn:aws:sqs:eu-west-1:111122223333:rest-sbx"
      StateMachineArn = "arn:aws:states:eu-west-1:111122223333:stateMachine:ebr-sbx"
      TableArn        = "arn:aws:dynamodb:eu-west-1:111122223333:table/sbx"
    }
  }
}

mock_resource "aws_cloudfront_distribution" {
  defaults = {
    arn         = "arn:aws:cloudfront::111122223333:distribution/E123"
    domain_name = "d123.cloudfront.net"
    id          = "E123"
  }
}

mock_resource "aws_cloudfront_function" {
  defaults = {
    arn = "arn:aws:cloudfront::111122223333:function/mocked"
  }
}

mock_resource "aws_cloudfront_key_value_store" {
  defaults = {
    arn = "arn:aws:cloudfront::111122223333:key-value-store/mocked"
  }
}

mock_resource "aws_cloudfront_multitenant_distribution" {
  defaults = {
    arn         = "arn:aws:cloudfront::111122223333:distribution/E456"
    domain_name = "d456.cloudfront.net"
    id          = "E456"
  }
}

mock_resource "aws_cloudfront_realtime_log_config" {
  defaults = {
    arn = "arn:aws:cloudfront::111122223333:realtime-log-config/mocked"
  }
}

mock_resource "aws_cloudtrail" {
  defaults = {
    arn         = "arn:aws:cloudtrail:eu-west-1:111122223333:trail/mocked"
    home_region = "eu-west-1"
  }
}

mock_resource "aws_cloudwatch_alarm_mute_rule" {
  defaults = {
    arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm-mute-rule:mock"
  }
}

mock_resource "aws_cloudwatch_composite_alarm" {
  defaults = {
    arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:composite"
  }
}

mock_resource "aws_cloudwatch_contributor_insight_rule" {
  defaults = {
    resource_arn = "arn:aws:cloudwatch:eu-west-1:111122223333:insight-rule/mock"
  }
}

mock_resource "aws_cloudwatch_contributor_managed_insight_rule" {
  defaults = {
    arn       = "arn:aws:cloudwatch:eu-west-1:111122223333:insight-rule/mock-managed"
    rule_name = "AWS-managed"
  }
}

mock_resource "aws_cloudwatch_dashboard" {
  defaults = {
    dashboard_arn = "arn:aws:cloudwatch::111122223333:dashboard/orders-dev-api"
  }
}

mock_resource "aws_cloudwatch_event_api_destination" {
  defaults = {
    arn = "arn:aws:events:eu-west-1:111122223333:api-destination/shop-dev-orders-crm/11111111-1111-4111-8111-111111111111"
  }
}

mock_resource "aws_cloudwatch_event_bus" {
  defaults = {
    arn = "arn:aws:events:eu-west-1:111122223333:event-bus/shop-dev-orders"
  }
}

mock_resource "aws_cloudwatch_event_endpoint" {
  defaults = {
    endpoint_url = "https://abcde.veo.endpoint.events.amazonaws.com/"
  }
}

mock_resource "aws_cloudwatch_event_rule" {
  defaults = {
    arn = "arn:aws:events:eu-west-1:111122223333:rule/mocked"
  }
}

mock_resource "aws_cloudwatch_log_anomaly_detector" {
  defaults = {
    arn = "arn:aws:logs:eu-west-1:111122223333:anomaly-detector:00000000-0000-0000-0000-000000000000"
  }
}

mock_resource "aws_cloudwatch_log_delivery" {
  defaults = {
    arn = "arn:aws:logs:eu-west-1:111122223333:delivery:mocked"
    id  = "mocked"
  }
}

mock_resource "aws_cloudwatch_log_delivery_destination" {
  defaults = {
    arn = "arn:aws:logs:eu-west-1:111122223333:delivery-destination:mocked"
  }
}

mock_resource "aws_cloudwatch_log_delivery_source" {
  defaults = {
    arn = "arn:aws:logs:eu-west-1:111122223333:delivery-source:mocked"
  }
}

mock_resource "aws_cloudwatch_log_group" {
  defaults = {
    arn = "arn:aws:logs:eu-west-1:111122223333:log-group:mocked"
    id  = "/aws/lambda/orders-api"
  }
}

mock_resource "aws_cloudwatch_log_stream" {
  defaults = {
    arn = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/lambda/orders-api:log-stream:mocked"
  }
}

mock_resource "aws_cloudwatch_metric_alarm" {
  defaults = {
    arn = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:mocked"
  }
}

mock_resource "aws_cloudwatch_metric_stream" {
  defaults = {
    arn = "arn:aws:cloudwatch:eu-west-1:111122223333:metric-stream/mocked"
  }
}

mock_resource "aws_cognito_identity_pool" {
  defaults = {
    id = "eu-west-1:11111111-1111-4111-8111-111111111111"
  }
}

mock_resource "aws_cognito_user_pool" {
  defaults = {
    arn      = "arn:aws:cognito-idp:eu-west-1:111122223333:userpool/us-east-1_AbCdEf123"
    endpoint = "cognito-idp.eu-west-1.amazonaws.com/us-east-1_AbCdEf123"
    id       = "us-east-1_AbCdEf123"
  }
}

mock_resource "aws_cognito_user_pool_client" {
  defaults = {
    id = "publicclient"
  }
}

mock_resource "aws_config_config_rule" {
  defaults = {
    arn = "arn:aws:config:eu-west-1:111122223333:config-rule/mocked"
  }
}

mock_resource "aws_config_configuration_aggregator" {
  defaults = {
    arn = "arn:aws:config:eu-west-1:111122223333:config-aggregator/mocked"
  }
}

mock_resource "aws_config_conformance_pack" {
  defaults = {
    arn = "arn:aws:config:eu-west-1:111122223333:conformance-pack/mocked"
  }
}

mock_resource "aws_config_connector" {
  defaults = {
    arn = "arn:aws:config:eu-west-1:111122223333:connector/mocked"
  }
}

mock_resource "aws_config_organization_custom_policy_rule" {
  defaults = {
    arn = "arn:aws:config:eu-west-1:111122223333:organization-config-rule/p"
  }
}

mock_resource "aws_config_organization_custom_rule" {
  defaults = {
    arn = "arn:aws:config:eu-west-1:111122223333:organization-config-rule/l"
  }
}

mock_resource "aws_config_organization_managed_rule" {
  defaults = {
    arn = "arn:aws:config:eu-west-1:111122223333:organization-config-rule/m"
  }
}

mock_resource "aws_customer_gateway" {
  defaults = {
    id = "cgw-0123456789abcdef0"
  }
}

mock_resource "aws_dax_cluster" {
  defaults = {
    arn             = "arn:aws:dax:eu-west-1:111122223333:cache/shop-prod-orders"
    cluster_address = "shop-prod-orders.l6fzcv.dax-clusters.eu-west-1.amazonaws.com"
    id              = "shop-prod-orders"
    port            = 9111
  }
}

mock_resource "aws_db_instance" {
  defaults = {
    address                  = "shop-prod-orders.c1a2b3c4d5e6.eu-west-1.rds.amazonaws.com"
    arn                      = "arn:aws:rds:eu-west-1:111122223333:db:shop-prod-orders"
    availability_zone        = "eu-west-1a"
    engine                   = "postgres"
    engine_lifecycle_support = "open-source-rds-extended-support"
    engine_version_actual    = "18.1"
    kms_key_id               = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    resource_id              = "db-ABCDEFGHIJKL01234"
    username                 = "dbadmin"
  }
}

mock_resource "aws_db_instance_automated_backups_replication" {
  defaults = {
    id = "arn:aws:rds:eu-west-1:111122223333:auto-backup:ab-abc123"
  }
}

mock_resource "aws_db_option_group" {
  defaults = {
    name = "shop-prod-orders-mysql-20261224"
  }
}

mock_resource "aws_db_proxy" {
  defaults = {
    arn      = "arn:aws:rds:eu-west-1:111122223333:db-proxy:prx-0123456789abcdef0"
    endpoint = "shop-prod-orders.proxy-c1a2b3c4d5e6.eu-west-1.rds.amazonaws.com"
  }
}

mock_resource "aws_db_proxy_default_target_group" {
  defaults = {
    name = "default"
  }
}

mock_resource "aws_db_proxy_endpoint" {
  defaults = {
    endpoint = "mocked.endpoint.proxy-abcdefghijkl.eu-west-1.rds.amazonaws.com"
  }
}

mock_resource "aws_db_subnet_group" {
  defaults = {
    arn    = "arn:aws:rds:eu-west-1:111122223333:subgrp:shop-prod-orders"
    region = "eu-west-1"
  }
}

mock_resource "aws_default_security_group" {
  defaults = {
    id = "sg-0123456789abcdef0"
  }
}

mock_resource "aws_detective_graph" {
  defaults = {
    graph_arn = "arn:aws:detective:eu-west-1:111122223333:graph:0123456789abcdef0123456789abcdef"
  }
}

mock_resource "aws_docdb_cluster" {
  defaults = {
    arn                 = "arn:aws:rds:eu-west-1:111122223333:cluster:shop-prod-documents"
    cluster_identifier  = "shop-prod-documents"
    cluster_resource_id = "cluster-ABCD"
    endpoint            = "shop-prod-documents.cluster-abc.eu-west-1.docdb.amazonaws.com"
    reader_endpoint     = "shop-prod-documents.cluster-ro-abc.eu-west-1.docdb.amazonaws.com"
  }
}

mock_resource "aws_docdb_cluster_snapshot" {
  defaults = {
    db_cluster_snapshot_arn = "arn:aws:rds:eu-west-1:111122223333:cluster-snapshot:mocked"
  }
}

mock_resource "aws_dsql_cluster" {
  defaults = {
    arn                       = "arn:aws:dsql:eu-west-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st"
    identifier                = "abcde1f234ghijklmnop5qr6st"
    vpc_endpoint_service_name = "com.amazonaws.eu-west-1.dsql-fnh4"
  }
}

mock_resource "aws_dsql_stream" {
  defaults = {
    arn               = "arn:aws:dsql:eu-west-1:111122223333:cluster/abcde1f234ghijklmnop5qr6st/stream/zyxwv1u234tsrqponmlk5ji6hg"
    stream_identifier = "zyxwv1u234tsrqponmlk5ji6hg"
  }
}

mock_resource "aws_dynamodb_table" {
  defaults = {
    arn        = "arn:aws:dynamodb:eu-west-1:111122223333:table/shop-dev-orders"
    id         = "shop-dev-orders"
    stream_arn = "arn:aws:dynamodb:eu-west-1:111122223333:table/shop-dev-orders/stream/2026-12-24T00:00:00.000"
  }
}

mock_resource "aws_ec2_capacity_reservation" {
  defaults = {
    id = "cr-0123456789abcdef0"
  }
}

mock_resource "aws_ec2_client_vpn_endpoint" {
  defaults = {
    arn                     = "arn:aws:ec2:eu-west-1:111122223333:client-vpn-endpoint/cvpn-endpoint-0123456789abcdef0"
    dns_name                = "*.cvpn-endpoint-0123456789abcdef0.prod.clientvpn.eu-west-1.amazonaws.com"
    id                      = "cvpn-endpoint-0123456789abcdef0"
    self_service_portal_url = "https://self-service.clientvpn.amazonaws.com/endpoints/cvpn-endpoint-0123456789abcdef0"
  }
}

mock_resource "aws_ec2_instance_connect_endpoint" {
  defaults = {
    arn = "arn:aws:ec2:eu-west-1:111122223333:instance-connect-endpoint/eice-0123456789abcdef0"
  }
}

mock_resource "aws_ec2_traffic_mirror_filter" {
  defaults = {
    id = "tmf-0bbbbbbbbbbbbbbbb"
  }
}

mock_resource "aws_ec2_traffic_mirror_session" {
  defaults = {
    id = "tms-0cccccccccccccccc"
  }
}

mock_resource "aws_ec2_traffic_mirror_target" {
  defaults = {
    arn = "arn:aws:ec2:eu-west-1:111122223333:traffic-mirror-target/tmt-0aaaaaaaaaaaaaaaa"
    id  = "tmt-0aaaaaaaaaaaaaaaa"
  }
}

mock_resource "aws_ec2_transit_gateway" {
  defaults = {
    arn = "arn:aws:ec2:eu-west-1:111122223333:transit-gateway/tgw-0123456789abcdef0"
    id  = "tgw-0123456789abcdef0"
  }
}

mock_resource "aws_ec2_transit_gateway_metering_policy" {
  defaults = {
    transit_gateway_metering_policy_id = "tgw-mp-0123456789abcdef0"
  }
}

mock_resource "aws_ec2_transit_gateway_peering_attachment" {
  defaults = {
    id = "tgw-attach-0cccccccccccccccc"
  }
}

mock_resource "aws_ec2_transit_gateway_peering_attachment_accepter" {
  defaults = {
    id = "tgw-attach-0bbbbbbbbbbbbbbbb"
  }
}

mock_resource "aws_ec2_transit_gateway_route_table" {
  defaults = {
    id = "tgw-rtb-0123456789abcdef0"
  }
}

mock_resource "aws_ec2_transit_gateway_vpc_attachment" {
  defaults = {
    arn = "arn:aws:ec2:eu-west-1:111122223333:transit-gateway-attachment/tgw-attach-0123456789abcdef0"
    id  = "tgw-attach-0123456789abcdef0"
  }
}

mock_resource "aws_ec2_transit_gateway_vpc_attachment_accepter" {
  defaults = {
    id = "tgw-attach-0aaaaaaaaaaaaaaaa"
  }
}

mock_resource "aws_ecr_repository" {
  defaults = {
    arn            = "arn:aws:ecr:eu-west-1:111122223333:repository/mocked"
    repository_url = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/mocked"
  }
}

mock_resource "aws_ecs_capacity_provider" {
  defaults = {
    arn = "arn:aws:ecs:eu-west-1:111122223333:capacity-provider/mocked"
  }
}

mock_resource "aws_ecs_cluster" {
  defaults = {
    arn = "arn:aws:ecs:eu-west-1:111122223333:cluster/shop-prod-main"
    id  = "arn:aws:ecs:eu-west-1:111122223333:cluster/shop-prod-main"
  }
}

mock_resource "aws_ecs_daemon_task_definition" {
  defaults = {
    arn = "arn:aws:ecs:eu-west-1:111122223333:daemon-task-definition/mocked:1"
  }
}

mock_resource "aws_ecs_task_definition" {
  defaults = {
    arn = "arn:aws:ecs:eu-west-1:111122223333:task-definition/mocked:1"
  }
}

mock_resource "aws_efs_access_point" {
  defaults = {
    arn = "arn:aws:elasticfilesystem:eu-west-1:111122223333:access-point/fsap-0123456789abcdef0"
  }
}

mock_resource "aws_efs_file_system" {
  defaults = {
    arn      = "arn:aws:elasticfilesystem:eu-west-1:111122223333:file-system/fs-0123456789abcdef0"
    dns_name = "fs-0123456789abcdef0.efs.eu-west-1.amazonaws.com"
    id       = "fs-0123456789abcdef0"
  }
}

mock_resource "aws_eks_cluster" {
  defaults = {
    arn                   = "arn:aws:eks:eu-west-1:111122223333:cluster/shop-prod-main"
    certificate_authority = [{ data = "Q0E=" }]
    endpoint              = "https://ABC.eks.amazonaws.com"
    identity              = [{ oidc = [{ issuer = "https://oidc.eks.eu-west-1.amazonaws.com/id/ABC" }] }]
  }
}

mock_resource "aws_elasticache_cluster" {
  defaults = {
    arn             = "arn:aws:elasticache:eu-west-1:111122223333:cluster:shop-prod-orders"
    cluster_address = "shop-prod-orders.x2e9hv.cfg.use1.cache.amazonaws.com"
    id              = "shop-prod-orders"
  }
}

mock_resource "aws_elasticache_global_replication_group" {
  defaults = {
    global_replication_group_id = "ldgnf-shop-prod-orders"
  }
}

mock_resource "aws_elasticache_replication_group" {
  defaults = {
    arn                            = "arn:aws:elasticache:eu-west-1:111122223333:replicationgroup:shop-prod-orders"
    configuration_endpoint_address = "clustercfg.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
    id                             = "shop-prod-orders"
    primary_endpoint_address       = "master.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
    reader_endpoint_address        = "replica.shop-prod-orders.x2e9hv.use1.cache.amazonaws.com"
  }
}

mock_resource "aws_elasticache_serverless_cache" {
  defaults = {
    arn             = "arn:aws:elasticache:eu-west-1:111122223333:serverlesscache:shop-prod-orders"
    endpoint        = [{ address = "shop-prod-orders-x2e9hv.serverless.use1.cache.amazonaws.com", port = 6379 }]
    id              = "shop-prod-orders"
    reader_endpoint = [{ address = "shop-prod-orders-x2e9hv.serverless.use1.cache.amazonaws.com", port = 6380 }]
  }
}

mock_resource "aws_elasticache_user" {
  defaults = {
    arn = "arn:aws:elasticache:eu-west-1:111122223333:user:mocked"
  }
}

mock_resource "aws_eventbridgev2_event_bus" {
  defaults = {
    arn = "arn:aws:events:eu-west-1:111122223333:event-busv2/shop-dev-orders/abcdefghijklmnopqrstuvwxy"
  }
}

mock_resource "aws_fis_experiment_template" {
  defaults = {
    id = "EXT123AbCdEfGhIjK"
  }
}

mock_resource "aws_globalaccelerator_accelerator" {
  defaults = {
    arn                 = "arn:aws:globalaccelerator::111122223333:accelerator/acc-1"
    dns_name            = "a123.awsglobalaccelerator.com"
    dual_stack_dns_name = ""
    hosted_zone_id      = "Z2BJ6XQ5FK7U4H"
    id                  = "arn:aws:globalaccelerator::111122223333:accelerator/acc-1"
  }
}

mock_resource "aws_globalaccelerator_listener" {
  defaults = {
    arn = "arn:aws:globalaccelerator::111122223333:accelerator/acc-1/listener/lis-1"
    id  = "arn:aws:globalaccelerator::111122223333:accelerator/acc-1/listener/lis-1"
  }
}

mock_resource "aws_glue_catalog" {
  defaults = {
    arn = "arn:aws:glue:eu-west-1:111122223333:catalog/s3tablescatalog"
  }
}

mock_resource "aws_glue_crawler" {
  defaults = {
    arn = "arn:aws:glue:eu-west-1:111122223333:crawler/mocked"
  }
}

mock_resource "aws_glue_data_catalog_encryption_settings" {
  defaults = {
    id = "111122223333"
  }
}

mock_resource "aws_glue_job" {
  defaults = {
    arn = "arn:aws:glue:eu-west-1:111122223333:job/mocked"
  }
}

mock_resource "aws_glue_registry" {
  defaults = {
    arn = "arn:aws:glue:eu-west-1:111122223333:registry/mocked"
  }
}

mock_resource "aws_guardduty_detector" {
  defaults = {
    arn = "arn:aws:guardduty:eu-west-1:111122223333:detector/0123456789abcdef0123456789abcdef"
    id  = "0123456789abcdef0123456789abcdef"
  }
}

mock_resource "aws_guardduty_malware_protection_plan" {
  defaults = {
    arn = "arn:aws:guardduty:eu-west-1:111122223333:malware-protection-plan/mocked"
  }
}

mock_resource "aws_iam_group" {
  defaults = {
    arn = "arn:aws:iam::111122223333:group/shop-dev-worker"
    id  = "shop-dev-worker"
  }
}

mock_resource "aws_iam_instance_profile" {
  defaults = {
    arn = "arn:aws:iam::111122223333:instance-profile/mocked"
  }
}

mock_resource "aws_iam_openid_connect_provider" {
  defaults = {
    arn = "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
  }
}

mock_resource "aws_iam_outbound_web_identity_federation" {
  defaults = {
    issuer_identifier = "https://example.tokens.sts.global.api.aws"
  }
}

mock_resource "aws_iam_policy" {
  defaults = {
    arn = "arn:aws:iam::111122223333:policy/shop-dev-worker-orders"
  }
}

mock_resource "aws_iam_role" {
  defaults = {
    arn       = "arn:aws:iam::111122223333:role/mocked"
    id        = "shop-dev-worker"
    unique_id = "AROAEXAMPLEUNIQUEID01"
  }
}

mock_resource "aws_iam_saml_provider" {
  defaults = {
    arn = "arn:aws:iam::111122223333:saml-provider/shop-dev-sso-okta"
  }
}

mock_resource "aws_iam_user" {
  defaults = {
    arn = "arn:aws:iam::111122223333:user/shop-dev-worker"
    id  = "shop-dev-worker"
  }
}

mock_resource "aws_iam_user_login_profile" {
  defaults = {
    encrypted_password = "ZW5jcnlwdGVk"
  }
}

mock_resource "aws_iam_user_ssh_key" {
  defaults = {
    ssh_public_key_id = "APKAEXAMPLE"
  }
}

mock_resource "aws_identitystore_group" {
  defaults = {
    group_id = "11111111-1111-1111-1111-111111111111"
  }
}

mock_resource "aws_identitystore_user" {
  defaults = {
    user_id = "22222222-2222-2222-2222-222222222222"
  }
}

mock_resource "aws_inspector2_filter" {
  defaults = {
    arn = "arn:aws:inspector2:eu-west-1:111122223333:owner/111122223333/filter/0123456789abcdef"
  }
}

mock_resource "aws_instance" {
  defaults = {
    arn                          = "arn:aws:ec2:eu-west-1:111122223333:instance/i-0123456789abcdef0"
    id                           = "i-0123456789abcdef0"
    primary_network_interface_id = "eni-0123456789abcdef0"
  }
}

mock_resource "aws_internetmonitor_monitor" {
  defaults = {
    arn = "arn:aws:internetmonitor:eu-west-1:111122223333:monitor/x"
  }
}

mock_resource "aws_keyspaces_keyspace" {
  defaults = {
    arn = "arn:aws:cassandra:eu-west-1:111122223333:/keyspace/shop_dev_web_orders/"
  }
}

mock_resource "aws_keyspaces_table" {
  defaults = {
    arn = "arn:aws:cassandra:eu-west-1:111122223333:/keyspace/shop_dev_web_orders/table/orders"
    id  = "shop_dev_web_orders/orders"
  }
}

mock_resource "aws_kinesis_firehose_delivery_stream" {
  defaults = {
    arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/shop-dev-events"
  }
}

mock_resource "aws_kinesis_stream" {
  defaults = {
    arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/pipe-sbx"
    id  = "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main"
  }
}

mock_resource "aws_kinesis_stream_consumer" {
  defaults = {
    arn = "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-dev-main/consumer/mocked:1"
  }
}

mock_resource "aws_kms_key" {
  defaults = {
    arn    = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    key_id = "0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  }
}

mock_resource "aws_kms_replica_key" {
  defaults = {
    arn    = "arn:aws:kms:eu-west-1:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab"
    key_id = "mrk-1234abcd12ab34cd56ef1234567890ab"
  }
}

mock_resource "aws_lambda_alias" {
  defaults = {
    arn        = "arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-orders:live"
    invoke_arn = "invoke-alias"
  }
}

mock_resource "aws_lambda_capacity_provider" {
  defaults = {
    arn = "arn:aws:lambda:eu-west-1:111122223333:capacity-provider:shop-prod-orders"
  }
}

mock_resource "aws_lambda_function" {
  defaults = {
    arn        = "arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-orders"
    invoke_arn = "invoke-function"
    version    = "1"
  }
}

mock_resource "aws_lambda_invocation" {
  defaults = {
    result = "{\"status\":101,\"body\":\"ok\"}"
  }
}

mock_resource "aws_lambda_layer_version" {
  defaults = {
    arn       = "arn:aws:lambda:eu-west-1:111122223333:layer:shop-prod-orders-shared:3"
    layer_arn = "arn:aws:lambda:eu-west-1:111122223333:layer:shop-prod-orders-shared"
    version   = "3"
  }
}

mock_resource "aws_lambdacore_network_connector" {
  defaults = {
    arn                = "arn:aws:lambda:eu-west-1:111122223333:network-connector:nc-0a1b2c3d"
    latest_version_arn = "arn:aws:lambda:eu-west-1:111122223333:network-connector:nc-0a1b2c3d:4"
  }
}

mock_resource "aws_lambdamicrovms_image" {
  defaults = {
    arn                         = "arn:aws:lambda:eu-west-1:111122223333:microvm-image:shop-prod-runner"
    latest_active_image_version = "1.0"
  }
}

mock_resource "aws_lambdaweb_function" {
  defaults = {
    arn = "arn:aws:lambda:eu-west-1:111122223333:web-function/shop-prod-web"
  }
}

mock_resource "aws_lambdaweb_function_endpoint" {
  defaults = {
    arn         = "arn:aws:lambda:eu-west-1:111122223333:web-function/shop-prod-web/endpoint/live"
    domain_name = "abc.b7t.lambda-web.eu-west-1.on.aws"
  }
}

mock_resource "aws_launch_template" {
  defaults = {
    id             = "lt-0123456789abcdef0"
    latest_version = 7
  }
}

mock_resource "aws_lb" {
  defaults = {
    arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/x/0123456789abcdef"
    arn_suffix = "app/x/0123456789abcdef"
  }
}

mock_resource "aws_lb_listener" {
  defaults = {
    arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:listener/app/x/0123456789abcdef/0123456789abcdef"
  }
}

mock_resource "aws_lb_target_group" {
  defaults = {
    arn        = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:targetgroup/mocked/0123456789abcdef"
    arn_suffix = "targetgroup/mocked/0123456789abcdef"
  }
}

mock_resource "aws_lb_trust_store" {
  defaults = {
    arn = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:truststore/mocked/0123456789abcdef"
  }
}

mock_resource "aws_licensemanager_grant" {
  defaults = {
    arn = "arn:aws:license-manager::999988887777:grant:g-123e4567e89b12d3a456426655440001"
  }
}

mock_resource "aws_licensemanager_license_configuration" {
  defaults = {
    arn = "arn:aws:license-manager:eu-west-1:111122223333:license-configuration:lic-1"
  }
}

mock_resource "aws_macie2_account" {
  defaults = {
    id           = "macie-1"
    service_role = "arn:aws:iam::111122223333:role/aws-service-role/macie.amazonaws.com/AWSServiceRoleForAmazonMacie"
  }
}

mock_resource "aws_mailmanager_archive" {
  defaults = {
    arn = "arn:aws:ses:eu-west-1:111122223333:mailmanager-archive/a-0123456789abcdef"
    id  = "a-0123456789abcdef"
  }
}

mock_resource "aws_mailmanager_ingress_point" {
  defaults = {
    a_record = "abc.def.mail-manager-smtp.amazonaws.com"
    arn      = "arn:aws:ses:eu-west-1:111122223333:mailmanager-ingress-point/inp-0123456789abcdef"
    id       = "inp-0123456789abcdef"
  }
}

mock_resource "aws_mailmanager_relay" {
  defaults = {
    id = "rl-0123456789abcdef"
  }
}

mock_resource "aws_mailmanager_rule_set" {
  defaults = {
    arn = "arn:aws:ses:eu-west-1:111122223333:mailmanager-rule-set/rs-0123456789abcdef"
    id  = "rs-0123456789abcdef"
  }
}

mock_resource "aws_mailmanager_traffic_policy" {
  defaults = {
    id = "tp-0123456789abcdef"
  }
}

mock_resource "aws_memorydb_cluster" {
  defaults = {
    arn              = "arn:aws:memorydb:eu-west-1:111122223333:cluster/shop-prod-orders"
    cluster_endpoint = [{ address = "clustercfg.shop-prod-orders.abc123.memorydb.eu-west-1.amazonaws.com", port = 6379 }]
    engine_version   = "7.3"
    id               = "shop-prod-orders"
  }
}

mock_resource "aws_memorydb_multi_region_cluster" {
  defaults = {
    multi_region_cluster_name = "ldgnf-shop-prod-orders"
  }
}

mock_resource "aws_memorydb_user" {
  defaults = {
    arn = "arn:aws:memorydb:eu-west-1:111122223333:user/mocked"
  }
}

mock_resource "aws_nat_gateway" {
  defaults = {
    id = "nat-0123456789abcdef0"
  }
}

mock_resource "aws_neptune_cluster" {
  defaults = {
    arn                 = "arn:aws:rds:eu-west-1:111122223333:cluster:shop-prod-graph"
    cluster_resource_id = "cluster-ABCD1234EFGH5678IJKL9012"
    endpoint            = "shop-prod-graph.cluster-abcdefgh1234.eu-west-1.neptune.amazonaws.com"
    id                  = "shop-prod-graph"
    reader_endpoint     = "shop-prod-graph.cluster-ro-abcdefgh1234.eu-west-1.neptune.amazonaws.com"
  }
}

mock_resource "aws_neptune_cluster_endpoint" {
  defaults = {
    endpoint = "shop-prod-graph-mocked.cluster-custom-abcdefgh1234.eu-west-1.neptune.amazonaws.com"
  }
}

mock_resource "aws_neptune_subnet_group" {
  defaults = {
    region = "eu-west-1"
  }
}

mock_resource "aws_networkflowmonitor_monitor" {
  defaults = {
    monitor_arn = "arn:aws:networkflowmonitor:eu-west-1:111122223333:monitor/x"
  }
}

mock_resource "aws_networkflowmonitor_scope" {
  defaults = {
    scope_arn = "arn:aws:networkflowmonitor:eu-west-1:111122223333:scope/0a1b"
  }
}

mock_resource "aws_networkmanager_site_to_site_vpn_attachment" {
  defaults = {
    id = "attachment-0123456789abcdef0"
  }
}

mock_resource "aws_networkmonitor_monitor" {
  defaults = {
    arn = "arn:aws:networkmonitor:eu-west-1:111122223333:monitor/x"
  }
}

mock_resource "aws_networkmonitor_probe" {
  defaults = {
    probe_id = "probe-1"
  }
}

mock_resource "aws_oam_link" {
  defaults = {
    arn = "arn:aws:oam:eu-west-1:111122223333:link/mocked"
  }
}

mock_resource "aws_oam_sink" {
  defaults = {
    arn = "arn:aws:oam:eu-west-1:999988887777:sink/0123abcd-1234-5678-90ab-cdef01234567"
  }
}

mock_resource "aws_observabilityadmin_s3_table_integration" {
  defaults = {
    arn                          = "arn:aws:observabilityadmin:eu-west-1:111122223333:s3tableintegration/mocked"
    destination_table_bucket_arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/aws-cloudwatch"
  }
}

mock_resource "aws_observabilityadmin_telemetry_enrichment" {
  defaults = {
    aws_resource_explorer_managed_view_arn = "arn:aws:resource-explorer-2:eu-west-1:111122223333:managed-view/mocked"
  }
}

mock_resource "aws_observabilityadmin_telemetry_pipeline" {
  defaults = {
    arn = "arn:aws:observabilityadmin:eu-west-1:111122223333:telemetry-pipeline/mocked"
  }
}

mock_resource "aws_opensearch_domain" {
  defaults = {
    arn                   = "arn:aws:es:eu-west-1:111122223333:domain/shop-dev-main"
    dashboard_endpoint    = "vpc-main.eu-west-1.es.amazonaws.com/_dashboards"
    dashboard_endpoint_v2 = "vpc-main.aos.eu-west-1.on.aws/_dashboards"
    domain_id             = "111122223333/shop-dev-main"
    endpoint              = "vpc-main.eu-west-1.es.amazonaws.com"
    endpoint_v2           = "vpc-main.aos.eu-west-1.on.aws"
  }
}

mock_resource "aws_opensearch_outbound_connection" {
  defaults = {
    id = "a1b2c3d4-5678-90ab-cdef-111122223333"
  }
}

mock_resource "aws_opensearch_package" {
  defaults = {
    id = "F111111111"
  }
}

mock_resource "aws_opensearch_package_association" {
  defaults = {
    reference_path = "analyzers/F111111111"
  }
}

mock_resource "aws_opensearch_vpc_endpoint" {
  defaults = {
    endpoint = "vpce-main.eu-west-1.es.amazonaws.com"
  }
}

mock_resource "aws_opensearchserverless_collection" {
  defaults = {
    arn                 = "arn:aws:aoss:eu-west-1:111122223333:collection/abc123"
    collection_endpoint = "https://abc123.aoss.eu-west-1.on.aws"
    dashboard_endpoint  = "https://abc123.aoss.eu-west-1.on.aws/_dashboards"
    id                  = "abc123"
  }
}

mock_resource "aws_opensearchserverless_collection_group" {
  defaults = {
    id = "group1"
  }
}

mock_resource "aws_organizations_account" {
  defaults = {
    id = "222233334444"
  }
}

mock_resource "aws_organizations_organization" {
  defaults = {
    roots                = [{ id = "r-ab12", arn = "arn:aws:organizations::111122223333:root/o-a1b2c3d4e5/r-ab12", name = "Root", policy_types = [] }]
    arn                  = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5"
    id                   = "o-a1b2c3d4e5"
    master_account_email = "aws@example.com"
    master_account_id    = "111122223333"
    name                 = "Root"
  }
}

mock_resource "aws_organizations_organizational_unit" {
  defaults = {
    arn = "arn:aws:organizations::111122223333:ou/o-a1b2c3d4e5/ou-ab12-00000000"
    id  = "ou-ab12-00000000"
  }
}

mock_resource "aws_organizations_policy" {
  defaults = {
    id = "p-abcd1234"
  }
}

mock_resource "aws_osis_pipeline" {
  defaults = {
    ingest_endpoint_urls = ["shop-dev-logs-abc.eu-west-1.osis.amazonaws.com"]
    pipeline_arn         = "arn:aws:osis:eu-west-1:111122223333:pipeline/shop-dev-logs"
  }
}

mock_resource "aws_pipes_pipe" {
  defaults = {
    arn = "arn:aws:pipes:eu-west-1:111122223333:pipe/shop-dev-orders"
    id  = "shop-dev-orders"
  }
}

mock_resource "aws_ram_permission" {
  defaults = {
    arn = "arn:aws:ram:eu-west-1:111122223333:permission/own"
  }
}

mock_resource "aws_ram_resource_share" {
  defaults = {
    arn = "arn:aws:ram:eu-west-1:111122223333:resource-share/1"
  }
}

mock_resource "aws_rds_cluster" {
  defaults = {
    arn                   = "arn:aws:rds:eu-west-1:111122223333:cluster:shop-prod-orders"
    cluster_resource_id   = "cluster-ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    endpoint              = "shop-prod-orders.cluster-abc.eu-west-1.rds.amazonaws.com"
    engine_version_actual = "17.7"
    id                    = "proxy-sbx-dev-it"
    reader_endpoint       = "shop-prod-orders.cluster-ro-abc.eu-west-1.rds.amazonaws.com"
  }
}

mock_resource "aws_rds_cluster_activity_stream" {
  defaults = {
    kinesis_stream_name = "aws-rds-das-cluster-ABCDEFGHIJKL01234"
  }
}

mock_resource "aws_rds_cluster_endpoint" {
  defaults = {
    endpoint = "reports.cluster-custom-abc.eu-west-1.rds.amazonaws.com"
  }
}

mock_resource "aws_rds_global_cluster" {
  defaults = {
    arn                   = "arn:aws:rds::111122223333:global-cluster:shop-prod-orders-global"
    endpoint              = "shop-prod-orders-global.global-abc.global.rds.amazonaws.com"
    engine_version_actual = "17.7"
    id                    = "shop-prod-orders-global"
  }
}

mock_resource "aws_rds_integration" {
  defaults = {
    arn = "arn:aws:rds:eu-west-1:111122223333:integration:11111111-1111-4111-8111-111111111111"
  }
}

mock_resource "aws_rds_shard_group" {
  defaults = {
    endpoint = "shop-prod-orders.limitless-abc.eu-west-1.rds.amazonaws.com"
  }
}

mock_resource "aws_redshift_cluster" {
  defaults = {
    arn                   = "arn:aws:redshift:eu-west-1:111122223333:cluster:shop-prod-reports"
    cluster_namespace_arn = "arn:aws:redshift:eu-west-1:111122223333:namespace:22222222-2222-4222-8222-222222222222"
    dns_name              = "shop-prod-reports.abc.eu-west-1.redshift.amazonaws.com"
  }
}

mock_resource "aws_redshift_endpoint_access" {
  defaults = {
    address = "offices.example"
  }
}

mock_resource "aws_redshift_usage_limit" {
  defaults = {
    id = "limit-1"
  }
}

mock_resource "aws_redshiftserverless_endpoint_access" {
  defaults = {
    address = "offices.example"
  }
}

mock_resource "aws_redshiftserverless_namespace" {
  defaults = {
    arn          = "arn:aws:redshift-serverless:eu-west-1:111122223333:namespace/22222222-2222-4222-8222-222222222222"
    namespace_id = "22222222-2222-4222-8222-222222222222"
  }
}

mock_resource "aws_redshiftserverless_usage_limit" {
  defaults = {
    arn = "arn:aws:redshift-serverless:eu-west-1:111122223333:usagelimit/limit-1"
    id  = "limit-1"
  }
}

mock_resource "aws_redshiftserverless_workgroup" {
  defaults = {
    arn      = "arn:aws:redshift-serverless:eu-west-1:111122223333:workgroup/33333333-3333-4333-8333-333333333333"
    endpoint = [{ address = "shop-prod-reports.111122223333.eu-west-1.redshift-serverless.amazonaws.com", port = 5439, vpc_endpoint = [] }]
  }
}

mock_resource "aws_resiliencehubv2_policy" {
  defaults = {
    arn = "arn:aws:resiliencehub:eu-west-1:111122223333:policy/p:1"
  }
}

mock_resource "aws_resiliencehubv2_service" {
  defaults = {
    arn = "arn:aws:resiliencehub:eu-west-1:111122223333:service/s:1"
  }
}

mock_resource "aws_resiliencehubv2_system" {
  defaults = {
    arn = "arn:aws:resiliencehub:eu-west-1:111122223333:system/s:1"
  }
}

mock_resource "aws_resiliencehubv2_user_journey" {
  defaults = {
    user_journey_id = "journey-1"
  }
}

mock_resource "aws_resourceexplorer2_index" {
  defaults = {
    arn = "arn:aws:resource-explorer-2:eu-west-1:111122223333:index/1"
  }
}

mock_resource "aws_resourceexplorer2_view" {
  defaults = {
    arn = "arn:aws:resource-explorer-2:eu-west-1:111122223333:view/a/1"
  }
}

mock_resource "aws_resourcegroups_group" {
  defaults = {
    arn = "arn:aws:resource-groups:eu-west-1:111122223333:group/mocked"
  }
}

mock_resource "aws_route53_key_signing_key" {
  defaults = {
    ds_record = "12345 13 2 ABCDEF"
  }
}

mock_resource "aws_route53_resolver_firewall_domain_list" {
  defaults = {
    arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-domain-list/rslvr-fdl-mock"
    id  = "rslvr-fdl-mock"
  }
}

mock_resource "aws_route53_resolver_firewall_rule_group" {
  defaults = {
    arn = "arn:aws:route53resolver:eu-west-1:111122223333:firewall-rule-group/rslvr-frg-mock"
    id  = "rslvr-frg-mock"
  }
}

mock_resource "aws_route53_resolver_query_log_config" {
  defaults = {
    arn = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-query-log-config/rqlc-mock"
    id  = "rqlc-mock"
  }
}

mock_resource "aws_route53_resolver_rule" {
  defaults = {
    arn = "arn:aws:route53resolver:eu-west-1:111122223333:resolver-rule/rslvr-rr-mock"
    id  = "rslvr-rr-mock"
  }
}

mock_resource "aws_route53_zone" {
  defaults = {
    arn          = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ"
    name_servers = ["ns-1.awsdns-01.org", "ns-2.awsdns-02.com"]
    zone_id      = "Z0123456789ABCDEFGHIJ"
  }
}

mock_resource "aws_route53profiles_profile" {
  defaults = {
    arn = "arn:aws:route53profiles:eu-west-1:111122223333:profile/rp-0123456789abcdef"
    id  = "rp-0123456789abcdef"
  }
}

mock_resource "aws_route53recoverycontrolconfig_cluster" {
  defaults = {
    arn               = "arn:aws:route53-recovery-control::111122223333:cluster/mocked"
    cluster_endpoints = [{ endpoint = "https://one.example.com", region = "eu-west-1" }]
  }
}

mock_resource "aws_route53recoverycontrolconfig_routing_control" {
  defaults = {
    arn = "arn:aws:route53-recovery-control::111122223333:controlpanel/0123456789abcdef0123456789abcdef/routingcontrol/0123456789abcdef"
  }
}

mock_resource "aws_rum_app_monitor" {
  defaults = {
    app_monitor_id = "1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    arn            = "arn:aws:rum:eu-west-1:111122223333:appmonitor/Orders-dev-shop-web"
    cw_log_group   = "/aws/vendedlogs/RUMService_Orders-dev-shop-web1a2b3c4d"
  }
}

mock_resource "aws_s3_access_point" {
  defaults = {
    arn = "arn:aws:s3express:eu-west-1:111122223333:accesspoint/mocked--euw1-az1--xa-s3"
  }
}

mock_resource "aws_s3_bucket" {
  defaults = {
    arn                         = "arn:aws:s3:::mock-bucket"
    bucket_regional_domain_name = "mock-bucket.s3.eu-west-1.amazonaws.com"
  }
}

mock_resource "aws_s3_directory_bucket" {
  defaults = {
    arn = "arn:aws:s3express:eu-west-1:111122223333:bucket/shop-dev-main--euw1-az1--x-s3"
  }
}

mock_resource "aws_s3control_access_grants_instance" {
  defaults = {
    access_grants_instance_arn = "arn:aws:s3:eu-west-1:111122223333:access-grants/default"
  }
}

mock_resource "aws_s3control_access_grants_location" {
  defaults = {
    access_grants_location_id = "0a1b2c3d-1111-2222-3333-444455556666"
  }
}

mock_resource "aws_s3control_multi_region_access_point" {
  defaults = {
    alias       = "mfzwi23gnjvgw.mrap"
    arn         = "arn:aws:s3::111122223333:accesspoint/mfzwi23gnjvgw.mrap"
    domain_name = "mfzwi23gnjvgw.mrap.accesspoint.s3-global.amazonaws.com"
    id          = "111122223333:shop-dev-files"
  }
}

mock_resource "aws_s3control_storage_lens_configuration" {
  defaults = {
    arn = "arn:aws:s3:eu-west-1:111122223333:storage-lens/mocked"
  }
}

mock_resource "aws_s3files_access_point" {
  defaults = {
    arn = "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0/access-point/fsap-0123456789abcdef0"
    id  = "fsap-0123456789abcdef0"
  }
}

mock_resource "aws_s3files_file_system" {
  defaults = {
    arn = "arn:aws:s3files:eu-west-1:111122223333:file-system/fs-0123456789abcdef0"
    id  = "fs-0123456789abcdef0"
  }
}

mock_resource "aws_s3tables_table" {
  defaults = {
    arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake/table/0f0f0f0f-0000-0000-0000-000000000000"
  }
}

mock_resource "aws_s3tables_table_bucket" {
  defaults = {
    arn = "arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-dev-lake"
  }
}

mock_resource "aws_s3vectors_vector_bucket" {
  defaults = {
    vector_bucket_arn = "arn:aws:s3vectors:eu-west-1:111122223333:bucket/shop-dev-knowledge"
  }
}

mock_resource "aws_scheduler_schedule" {
  defaults = {
    arn = "arn:aws:scheduler:eu-west-1:111122223333:schedule/shop-dev-nightly/mocked"
  }
}

mock_resource "aws_scheduler_schedule_group" {
  defaults = {
    arn = "arn:aws:scheduler:eu-west-1:111122223333:schedule-group/shop-dev-nightly"
    id  = "shop-dev-nightly"
  }
}

mock_resource "aws_secretsmanager_secret" {
  defaults = {
    arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-dev-api-AbCdEf"
    id  = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-dev-api-AbCdEf"
  }
}

mock_resource "aws_secretsmanager_secret_version" {
  defaults = {
    secret_arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:sandbox-AbCdEf"
  }
}

mock_resource "aws_security_group" {
  defaults = {
    arn = "arn:aws:ec2:eu-west-1:111122223333:security-group/sg-0123456789abcdef0"
    id  = "sg-0123456789abcdef0"
  }
}

mock_resource "aws_securitylake_custom_log_source" {
  defaults = {
    provider_details = [{ role_arn = "arn:aws:iam::111122223333:role/AmazonSecurityLake-Provider-OKTA", location = "s3://aws-security-data-lake-mocked/ext/OKTA/" }]
  }
}

mock_resource "aws_securitylake_data_lake" {
  defaults = {
    arn           = "arn:aws:securitylake:eu-west-1:111122223333:data-lake/default"
    s3_bucket_arn = "arn:aws:s3:::aws-security-data-lake-mocked"
  }
}

mock_resource "aws_securitylake_subscriber" {
  defaults = {
    id                  = "sub-1"
    resource_share_arn  = "arn:aws:ram:eu-west-1:111122223333:resource-share/1"
    resource_share_name = "LakeFormation-1"
    role_arn            = "arn:aws:iam::111122223333:role/AmazonSecurityLake-sub-1"
  }
}

mock_resource "aws_securitylake_subscriber_notification" {
  defaults = {
    subscriber_endpoint = "arn:aws:sqs:eu-west-1:111122223333:AmazonSecurityLake-sub-1"
  }
}

mock_resource "aws_sesv2_configuration_set" {
  defaults = {
    arn = "arn:aws:ses:eu-west-1:111122223333:configuration-set/shop-prod-email"
  }
}

mock_resource "aws_sesv2_email_identity" {
  defaults = {
    arn = "arn:aws:ses:eu-west-1:111122223333:identity/shop.example.com"
    id  = "shop.example.com"
  }
}

mock_resource "aws_sesv2_multi_region_endpoint" {
  defaults = {
    endpoint_id = "abc123.x1y"
  }
}

mock_resource "aws_sfn_activity" {
  defaults = {
    arn = "arn:aws:states:eu-west-1:111122223333:activity:shop-dev-flow-check"
  }
}

mock_resource "aws_sfn_alias" {
  defaults = {
    arn = "arn:aws:states:eu-west-1:111122223333:stateMachine:shop-dev-flow:live"
  }
}

mock_resource "aws_sfn_state_machine" {
  defaults = {
    arn                       = "arn:aws:states:eu-west-1:111122223333:stateMachine:shop-dev-flow"
    id                        = "arn:aws:states:eu-west-1:111122223333:stateMachine:shop-dev-flow"
    state_machine_version_arn = "arn:aws:states:eu-west-1:111122223333:stateMachine:shop-dev-flow:4"
  }
}

mock_resource "aws_sns_topic" {
  defaults = {
    arn = "arn:aws:sns:eu-west-1:111122223333:shop-dev-orders"
    id  = "arn:aws:sns:eu-west-1:111122223333:shop-dev-orders"
  }
}

mock_resource "aws_sqs_queue" {
  defaults = {
    arn = "arn:aws:sqs:eu-west-1:111122223333:pipe-sbx"
    id  = "https://sqs.eu-west-1.amazonaws.com/111122223333/shop-dev-orders"
    url = "https://sqs.eu-west-1.amazonaws.com/111122223333/bus-sbx"
  }
}

mock_resource "aws_ssm_association" {
  defaults = {
    association_id = "11111111-2222-4333-8444-555555555555"
  }
}

mock_resource "aws_ssm_document" {
  defaults = {
    arn = "arn:aws:ssm:eu-west-1:111122223333:document/mocked"
  }
}

mock_resource "aws_ssm_maintenance_window" {
  defaults = {
    id = "mw-0123456789abcdef0"
  }
}

mock_resource "aws_ssm_maintenance_window_target" {
  defaults = {
    id = "22222222-2222-4222-8222-222222222222"
  }
}

mock_resource "aws_ssm_parameter" {
  defaults = {
    arn = "arn:aws:ssm:eu-west-1:111122223333:parameter/shop/dev/api/mocked"
  }
}

mock_resource "aws_ssm_patch_baseline" {
  defaults = {
    arn  = "arn:aws:ssm:eu-west-1:111122223333:patchbaseline/pb-0123456789abcdef2"
    id   = "pb-0123456789abcdef2"
    json = "{}"
  }
}

mock_resource "aws_ssoadmin_application" {
  defaults = {
    arn = "arn:aws:sso::111122223333:application/ssoins-1234567890abcdef/apl-1234567890abcdef"
  }
}

mock_resource "aws_ssoadmin_permission_set" {
  defaults = {
    arn = "arn:aws:sso:::permissionSet/ssoins-1234567890abcdef/ps-1234567890abcdef"
  }
}

mock_resource "aws_ssoadmin_trusted_token_issuer" {
  defaults = {
    arn = "arn:aws:sso::111122223333:trustedTokenIssuer/ssoins-1234567890abcdef/tti-11111111-1111-1111-1111-111111111111"
  }
}

mock_resource "aws_synthetics_canary" {
  defaults = {
    arn        = "arn:aws:synthetics:eu-west-1:111122223333:canary:x"
    engine_arn = "arn:aws:lambda:eu-west-1:111122223333:function:cwsyn-orders-dev-shop-h-1a2b3c4d:1"
  }
}

mock_resource "aws_synthetics_group" {
  defaults = {
    arn = "arn:aws:synthetics:eu-west-1:111122223333:group:x"
  }
}

mock_resource "aws_verifiedpermissions_policy_store" {
  defaults = {
    arn = "arn:aws:verifiedpermissions::111122223333:policy-store/store-1"
    id  = "store-1"
  }
}

mock_resource "aws_verifiedpermissions_policy_template" {
  defaults = {
    policy_template_id = "template-1"
  }
}

mock_resource "aws_vpc" {
  defaults = {
    arn                       = "arn:aws:ec2:eu-west-1:111122223333:vpc/vpc-0123456789abcdef0"
    default_network_acl_id    = "acl-0123456789abcdef0"
    default_route_table_id    = "rtb-0123456789abcdef0"
    default_security_group_id = "sg-0123456789abcdef0"
    id                        = "vpc-0123456789abcdef0"
    ipv6_cidr_block           = "2a05:d018:1234:5600::/56"
  }
}

mock_resource "aws_vpc_endpoint" {
  defaults = {
    arn       = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint/vpce-0123456789abcdef0"
    dns_entry = [{ dns_name = "vpce-0123456789abcdef0.ssm.eu-west-1.vpce.amazonaws.com", hosted_zone_id = "Z0123456789ABCDEFGHIJ" }]
    id        = "vpce-0123456789abcdef0"
  }
}

mock_resource "aws_vpc_endpoint_service" {
  defaults = {
    arn                            = "arn:aws:ec2:eu-west-1:111122223333:vpc-endpoint-service/vpce-svc-0123456789abcdef0"
    availability_zones             = ["eu-west-1a", "eu-west-1b"]
    id                             = "vpce-svc-0123456789abcdef0"
    private_dns_name_configuration = [{ name = "_abc123", type = "TXT", value = "vpce:abc123", state = "pendingVerification" }]
    service_name                   = "com.amazonaws.vpce.eu-west-1.vpce-svc-0123456789abcdef0"
  }
}

mock_resource "aws_vpc_ipam" {
  defaults = {
    arn                      = "arn:aws:ec2::111122223333:ipam/ipam-0123456789abcdef0"
    id                       = "ipam-0123456789abcdef0"
    private_default_scope_id = "ipam-scope-0aaaaaaaaaaaaaaaa"
    public_default_scope_id  = "ipam-scope-0bbbbbbbbbbbbbbbb"
  }
}

mock_resource "aws_vpc_ipam_scope" {
  defaults = {
    id = "ipam-scope-0cccccccccccccccc"
  }
}

mock_resource "aws_vpc_peering_connection" {
  defaults = {
    accept_status = "pending-acceptance"
    id            = "pcx-0123456789abcdef0"
  }
}

mock_resource "aws_vpc_peering_connection_accepter" {
  defaults = {
    id = "pcx-0123456789abcdef0"
  }
}

mock_resource "aws_vpclattice_domain_verification" {
  defaults = {
    id               = "dv-0123456789abcdef0"
    status           = "PENDING"
    txt_record_name  = "_11111aaaaaaaaa"
    txt_record_value = "vpc-lattice:1111aaaaaaa"
  }
}

mock_resource "aws_vpclattice_listener" {
  defaults = {
    listener_id = "listener-0123456789abcdef0"
  }
}

mock_resource "aws_vpclattice_resource_configuration" {
  defaults = {
    arn = "arn:aws:vpc-lattice:eu-west-1:111122223333:resourceconfiguration/rcfg-0123456789abcdef0"
    id  = "rcfg-0123456789abcdef0"
  }
}

mock_resource "aws_vpclattice_resource_gateway" {
  defaults = {
    arn = "arn:aws:vpc-lattice:eu-west-1:111122223333:resourcegateway/rgw-0123456789abcdef0"
    id  = "rgw-0123456789abcdef0"
  }
}

mock_resource "aws_vpclattice_service" {
  defaults = {
    arn       = "arn:aws:vpc-lattice:eu-west-1:111122223333:service/svc-0123456789abcdef0"
    dns_entry = [{ domain_name = "prices.example.vpc-lattice-svcs.eu-west-1.on.aws", hosted_zone_id = "Z0123456789ABCDEFGHIJ" }]
    id        = "svc-0123456789abcdef0"
  }
}

mock_resource "aws_vpclattice_service_network" {
  defaults = {
    arn = "arn:aws:vpc-lattice:eu-west-1:111122223333:servicenetwork/sn-0123456789abcdef0"
    id  = "sn-0123456789abcdef0"
  }
}

mock_resource "aws_vpclattice_service_network_resource_association" {
  defaults = {
    dns_entry = [{ domain_name = "orders.example.vpc-lattice-rsc.eu-west-1.on.aws", hosted_zone_id = "Z1" }]
  }
}

mock_resource "aws_vpclattice_service_network_service_association" {
  defaults = {
    dns_entry = [{ domain_name = "prices.example.vpc-lattice-svcs.eu-west-1.on.aws", hosted_zone_id = "Z1" }]
  }
}

mock_resource "aws_vpclattice_service_network_vpc_association" {
  defaults = {
    id = "snva-0123456789abcdef0"
  }
}

mock_resource "aws_vpclattice_target_group" {
  defaults = {
    arn = "arn:aws:vpc-lattice:eu-west-1:111122223333:targetgroup/tg-0123456789abcdef0"
    id  = "tg-0123456789abcdef0"
  }
}

mock_resource "aws_vpn_concentrator" {
  defaults = {
    transit_gateway_attachment_id = "tgw-attach-0123456789abcdef1"
    vpn_concentrator_id           = "vcn-0123456789abcdef0"
  }
}

mock_resource "aws_vpn_gateway" {
  defaults = {
    id = "vgw-0123456789abcdef0"
  }
}

mock_resource "aws_wafv2_ip_set" {
  defaults = {
    arn = "arn:aws:wafv2:eu-west-1:111122223333:regional/ipset/mocked/0123"
  }
}

mock_resource "aws_wafv2_rule_group" {
  defaults = {
    arn = "arn:aws:wafv2:eu-west-1:111122223333:regional/rulegroup/mocked/0123"
  }
}

mock_resource "aws_wafv2_web_acl" {
  defaults = {
    arn = "arn:aws:wafv2:eu-west-1:111122223333:regional/webacl/mocked/0123"
  }
}

mock_data "aws_cloudwatch_log_data_protection_policy_document" {
  defaults = {
    json = "{}"
  }
}

mock_resource "aws_route_table" {
  defaults = {
    id = "rtb-0123456789abcdef0"
  }
}

mock_resource "aws_eip" {
  defaults = {
    allocation_id = "eipalloc-0123456789abcdef0"
    id            = "eipalloc-0123456789abcdef0"
    public_ip     = "203.0.113.9"
  }
}

mock_resource "aws_globalaccelerator_cross_account_attachment" {
  defaults = {
    arn = "arn:aws:globalaccelerator::111122223333:attachment/0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f"
  }
}

mock_resource "aws_vpc_ipam_resource_discovery" {
  defaults = {
    arn = "arn:aws:ec2::111122223333:ipam-resource-discovery/ipam-res-disco-0123456789abcdef0"
    id  = "ipam-res-disco-0123456789abcdef0"
  }
}

mock_resource "aws_vpc_ipam_pool" {
  defaults = {
    arn = "arn:aws:ec2::111122223333:ipam-pool/ipam-pool-0123456789abcdef0"
    id  = "ipam-pool-0123456789abcdef0"
  }
}

mock_data "aws_ssoadmin_instances" {
  defaults = {
    arns               = ["arn:aws:sso:::instance/ssoins-0123456789abcdef"]
    identity_store_ids = ["d-0123456789"]
  }
}

mock_ephemeral "aws_secretsmanager_secret_version" {
  defaults = {
    secret_string = "{\"username\":\"dbadmin\",\"password\":\"Example-password-0123456789\"}"
  }
}

mock_resource "aws_s3vectors_index" {
  defaults = {
    index_arn = "arn:aws:s3vectors:eu-west-1:111122223333:bucket/shop-prod-vectors/index/products"
  }
}
