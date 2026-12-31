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

provider "aws" {
  alias  = "management"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::123456789012:role/terraform"
  }
}

provider "aws" {
  alias  = "workload"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

provider "aws" {
  alias  = "partner"
  region = "us-west-2"

  assume_role {
    role_arn = "arn:aws:iam::999988887777:role/terraform"
  }
}

locals {
  organization     = "arn:aws:organizations::123456789012:organization/o-exampleorgid"
  workloads_ou     = "arn:aws:organizations::123456789012:ou/o-exampleorgid/ou-examplerootid111-exampleouid111"
  workload_account = "444455556666"
}

module "ram_organization" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.management }

  application = "platform"
  environment = "prod"
  name        = "shares"

  enable_organization_sharing = true
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "alerts"

  service_principals = {
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:us-east-1:111122223333:platform-prod-share-alerts" }
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "share-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "shares"
  tags        = { Team = "platform" }

  permissions = {
    use-pool = {
      resource_type = "ec2:IpamPool"
      actions       = ["ec2:GetIpamPoolAllocations", "ec2:GetIpamPoolCidrs", "ec2:AllocateIpamPoolCidr"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalTag/Team", values = ["network"] },
      ]
    }
  }

  shares = {
    network = {
      resource_arns = [
        "arn:aws:ec2:us-east-1:111122223333:transit-gateway/tgw-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:transit-gateway-multicast-domain/tgw-mcast-domain-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:prefix-list/pl-0123456789abcdef0",
        "arn:aws:ec2::111122223333:ipam-resource-discovery/ipam-res-disco-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:traffic-mirror-target/tmt-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:verified-access-group/vagr-0123456789abcdef0",
      ]
      share_with = [local.organization]
    }

    subnets = {
      resource_arns = [
        "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef1",
        "arn:aws:ec2:us-east-1:111122223333:security-group/sg-0123456789abcdef0",
      ]
      share_with = [local.workloads_ou]
    }

    addresses = {
      resource_arns = [
        "arn:aws:ec2::111122223333:ipam-pool/ipam-pool-0123456789abcdef0",
      ]
      share_with  = [local.workload_account]
      permissions = ["use-pool"]
    }

    dns = {
      resource_arns = [
        "arn:aws:route53resolver:us-east-1:111122223333:resolver-rule/rslvr-rr-0123456789abcdef0",
        "arn:aws:route53resolver:us-east-1:111122223333:firewall-rule-group/rslvr-frg-0123456789abcdef0",
        "arn:aws:route53resolver:us-east-1:111122223333:resolver-query-log-config/rqlc-0123456789abcdef0",
        "arn:aws:route53profiles:us-east-1:111122223333:profile/rp-0123456789abcdef0",
        "arn:aws:route53globalresolver::111122223333:dns-view/dnsv-abcdef1234567890",
      ]
      share_with = [local.organization]
    }

    firewall = {
      resource_arns = [
        "arn:aws:network-firewall:us-east-1:111122223333:firewall/central",
        "arn:aws:network-firewall:us-east-1:111122223333:firewall-policy/central",
        "arn:aws:network-firewall:us-east-1:111122223333:stateful-rulegroup/allowed-domains",
        "arn:aws:network-firewall:us-east-1:111122223333:stateless-rulegroup/drop-invalid",
      ]
      share_with = [local.organization]
    }

    app-network = {
      resource_arns = [
        "arn:aws:vpc-lattice:us-east-1:111122223333:service/svc-0123456789abcdef0",
        "arn:aws:vpc-lattice:us-east-1:111122223333:servicenetwork/sn-0123456789abcdef0",
        "arn:aws:vpc-lattice:us-east-1:111122223333:resourceconfiguration/rcfg-0123456789abcdef0",
        "arn:aws:servicediscovery:us-east-1:111122223333:namespace/ns-0123456789abcdef",
        "arn:aws:networkmanager::111122223333:core-network/core-network-0123456789abcdef0",
      ]
      share_with = [local.workloads_ou]
    }

    web = {
      resource_arns = [
        "arn:aws:elasticloadbalancing:us-east-1:111122223333:truststore/clients/0123456789abcdef",
        "arn:aws:apigateway:us-east-1:111122223333:/domainnames/api.example.com+abcd1234",
        "arn:aws:appsync:us-east-1:111122223333:apis/abcdefghijklmnopqrstuvwxyz",
        "arn:aws:cloudfront::111122223333:vpcorigin/vo_0123456789abcdefABCDEF",
      ]
      share_with = [local.workloads_ou]
    }

    security = {
      resource_arns = [
        "arn:aws:cloudhsm:us-east-1:111122223333:backup/backup-0123456789a",
        "arn:aws:s3:us-east-1:111122223333:access-grants/default",
        "arn:aws:mpa:us-east-1:111122223333:approval-team/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
        "arn:aws:ram:us-east-1:111122223333:permission/platform-read-only",
      ]
      share_with = [local.workloads_ou]
    }

    encryption = {
      resource_arns = [
        "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
      ]
      share_with = ["arn:aws:iam::444455556666:role/orders-api"]
    }

    certificates = {
      resource_arns = [
        "arn:aws:acm-pca:us-east-1:111122223333:certificate-authority/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
      ]
      share_with = [local.organization]
    }

    certificates-active-directory = {
      resource_arns = [
        "arn:aws:acm-pca:us-east-1:111122223333:certificate-authority/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
      ]
      share_with              = ["pca-connector-ad.amazonaws.com"]
      permissions             = ["AWSRAMBlankEndEntityCertificateAPIPassthroughIssuanceCertificateAuthority"]
      service_source_accounts = ["111122223333"]
    }

    compute = {
      resource_arns = [
        "arn:aws:ec2:us-east-1:111122223333:capacity-reservation/cr-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:dedicated-host/h-0123456789abcdef0",
        "arn:aws:ec2:us-east-1:111122223333:placement-group/low-latency",
        "arn:aws:ec2:us-east-1:111122223333:volume/vol-0123456789abcdef0",
      ]
      share_with = [local.workload_account]
    }

    images = {
      resource_arns = [
        "arn:aws:imagebuilder:us-east-1:111122223333:image/base/1.0.0/1",
        "arn:aws:imagebuilder:us-east-1:111122223333:component/hardening/1.0.0/1",
        "arn:aws:imagebuilder:us-east-1:111122223333:image-recipe/base/1.0.0",
        "arn:aws:imagebuilder:us-east-1:111122223333:container-recipe/base/1.0.0",
      ]
      share_with = [local.organization]
    }

    databases = {
      resource_arns = [
        "arn:aws:rds:us-east-1:111122223333:cluster:orders",
        "arn:aws:fsx:us-east-1:111122223333:volume/fs-0123456789abcdef0/fsvol-0123456789abcdef0",
        "arn:aws:backup:us-east-1:111122223333:backup-vault:air-gapped",
      ]
      share_with = [local.workload_account]
    }

    oracle = {
      resource_arns = [
        "arn:aws:odb:us-east-1:111122223333:cloud-exadata-infrastructure/exa_0123456789",
        "arn:aws:odb:us-east-1:111122223333:odb-network/odbnet_0123456789",
        "arn:aws:odb:us-east-1:111122223333:exascale-db-storage-vault/vault_0123456789",
      ]
      share_with = [local.workload_account]
    }

    data-catalog = {
      resource_arns = [
        "arn:aws:glue:us-east-1:111122223333:catalog",
        "arn:aws:glue:us-east-1:111122223333:database/sales",
        "arn:aws:glue:us-east-1:111122223333:table/sales/orders",
        "arn:aws:datazone:us-east-1:111122223333:domain/dzd_0123456789abcd",
      ]
      share_with = [local.workload_account]
    }

    ai = {
      resource_arns = [
        "arn:aws:bedrock:us-east-1:111122223333:custom-model/amazon.nova-lite-v1:0/abcdefghijkl",
        "arn:aws:sagemaker:us-east-1:111122223333:pipeline/training",
        "arn:aws:sagemaker:us-east-1:111122223333:hub/models",
        "arn:aws:sagemaker:us-east-1:111122223333:feature-group/customers",
        "arn:aws:sagemaker:us-east-1:111122223333:model-card/churn",
        "arn:aws:sagemaker:us-east-1:111122223333:model-package-group/churn",
        "arn:aws:sagemaker:us-east-1:111122223333:sagemaker-catalog/DefaultFeatureGroupCatalog",
        "arn:aws:sagemaker:us-east-1:111122223333:lineage-group/sagemaker-default-lineage-group",
        "arn:aws:sagemaker:us-east-1:111122223333:partner-app/app-0123456789AB",
        "arn:aws:sagemaker:us-east-1:111122223333:training-plan/gpu",
      ]
      share_with = [local.workloads_ou]
    }

    events = {
      resource_arns = [
        "arn:aws:events:us-east-1:111122223333:event-busv2/orders/EXAMPLE1234567890abcdef",
      ]
      share_with  = [local.workload_account]
      permissions = ["AWSRAMEventBridgeEventBusV2SubscribeOnly"]
    }

    settings = {
      resource_arns = [
        "arn:aws:ssm:us-east-1:111122223333:parameter/platform/base-image",
      ]
      share_with  = [local.workloads_ou]
      permissions = ["AWSRAMDefaultPermissionSSMParameterReadOnly"]
    }

    operations = {
      resource_arns = [
        "arn:aws:ssm:us-east-1:111122223333:document/patch-hosts",
        "arn:aws:resource-explorer-2:us-east-1:111122223333:view/all/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
        "arn:aws:resource-groups:us-east-1:111122223333:group/orders",
        "arn:aws:license-manager:us-east-1:111122223333:license-configuration:lic-0123456789abcdef0123456789abcdef",
      ]
      share_with = [local.workloads_ou]
    }

    incidents = {
      resource_arns = [
        "arn:aws:ssm-contacts:us-east-1:111122223333:contact/on-call",
        "arn:aws:ssm-incidents::111122223333:response-plan/outage",
      ]
      share_with = [local.workloads_ou]
    }

    ci-cd = {
      resource_arns = [
        "arn:aws:codebuild:us-east-1:111122223333:project/build",
        "arn:aws:codebuild:us-east-1:111122223333:report-group/tests",
        "arn:aws:codeconnections:us-east-1:111122223333:connection/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
      ]
      share_with = [local.workload_account]
    }

    recovery = {
      resource_arns = [
        "arn:aws:route53-recovery-control::111122223333:cluster/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
        "arn:aws:arc-region-switch::111122223333:plan/failover:abc123",
      ]
      share_with = [local.workloads_ou]
    }

    cost = {
      resource_arns = [
        "arn:aws:billing::111122223333:billingview/custom-1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
        "arn:aws:bcm-dashboards::111122223333:dashboard/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f",
      ]
      share_with = [local.workload_account]
    }

    text-messages = {
      resource_arns = [
        "arn:aws:sms-voice:us-east-1:111122223333:phone-number/phone-0123456789abcdef0123456789abcdef",
        "arn:aws:sms-voice:us-east-1:111122223333:pool/pool-0123456789abcdef0123456789abcdef",
        "arn:aws:sms-voice:us-east-1:111122223333:sender-id/EXAMPLE/IN",
        "arn:aws:sms-voice:us-east-1:111122223333:opt-out-list/Default",
      ]
      share_with = [local.workload_account]
    }

    partner = {
      resource_arns              = ["arn:aws:ec2:us-west-2:111122223333:transit-gateway/tgw-0123456789abcdef1"]
      share_with                 = ["999988887777"]
      allow_outside_organization = true
      region                     = "us-west-2"
    }
  }

  accept_shares = {
    vendor = "arn:aws:ram:us-east-1:888877776666:resource-share/12345678-abcd-1234-efgh-111111111111"
  }

  alerts = {
    failed = {
      sns_topic_arn = module.alerts.arn
    }

    all-changes-in-europe = {
      sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:platform-prod-share-alerts"
      only_failures = false
      region        = "eu-west-1"
      enabled       = false
    }
  }

  depends_on = [module.ram_organization]
}

module "ram_partner" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"
  providers = { aws = aws.partner }

  application = "partner"
  environment = "prod"
  name        = "shares"

  accept_shares = {
    platform = module.ram.share_arns["partner"]
  }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "workload" {
  provider = aws.workload

  transit_gateway_id = "tgw-0123456789abcdef0"
  vpc_id             = "vpc-0123456789abcdef0"
  subnet_ids         = ["subnet-0fedcba9876543210", "subnet-0fedcba9876543211"]

  depends_on = [module.ram]
}

resource "aws_route53_resolver_rule_association" "workload" {
  provider = aws.workload

  resolver_rule_id = "rslvr-rr-0123456789abcdef0"
  vpc_id           = "vpc-0123456789abcdef0"

  depends_on = [module.ram]
}
