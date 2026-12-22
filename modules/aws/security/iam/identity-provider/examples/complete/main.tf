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

# EKS cluster issuer (IRSA) and a corporate SAML identity provider in one call.
# The metadata document is a placeholder; replace it with the identity provider's XML.
module "identity_providers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "workforce"

  tags = {
    Team = "platform-security"
  }

  oidc = {
    create     = true
    url        = "https://oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE0000000000000000000000000"
    client_ids = ["sts.amazonaws.com"]
    thumbprints = [
      "9e99a48a9960b14926bb7f3b02e22da2b0ab7280",
    ]
  }

  saml = {
    create            = true
    metadata_document = <<-XML
      <md:EntityDescriptor xmlns:md="urn:oasis:names:tc:SAML:2.0:metadata" entityID="https://idp.example.com/saml">
        <md:IDPSSODescriptor protocolSupportEnumeration="urn:oasis:names:tc:SAML:2.0:protocol"/>
      </md:EntityDescriptor>
    XML
  }
}

output "saml_provider_arn" {
  value = module.identity_providers.saml_provider_arn
}
