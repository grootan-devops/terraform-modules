resource "terraform_data" "acme_endpoint" {
  count = var.acme == null ? 0 : 1

  input = var.acme.certificate_tags
}

resource "aws_cloudcontrolapi_resource" "acme_endpoint" {
  count = var.acme == null ? 0 : 1

  type_name = "AWS::CertificateManager::AcmeEndpoint"

  desired_state = jsonencode(merge(
    {
      AuthorizationBehavior = "PRE_APPROVED"
      Contact               = var.acme.contact_required ? "REQUIRED" : "NOT_REQUIRED"
      CertificateAuthority  = { PublicCertificateAuthority = { AllowedKeyAlgorithms = sort(var.acme.key_algorithms) } }
      Tags                  = [for key, value in local.tags : { Key = key, Value = value }]
    },
    { for tags in [var.acme.certificate_tags] : "CertificateTags" => [for key, value in tags : { Key = key, Value = value }] if length(tags) > 0 },
  ))

  lifecycle {
    replace_triggered_by = [terraform_data.acme_endpoint[0]]
  }
}

resource "terraform_data" "acme_domain" {
  for_each = local.acme_domains

  input = { endpoint_arn = local.acme_endpoint_arn, zone_id = each.value.zone_id }
}

resource "aws_cloudcontrolapi_resource" "acme_domain" {
  for_each = local.acme_domains

  type_name = "AWS::CertificateManager::AcmeDomainValidation"

  desired_state = jsonencode({
    AcmeEndpointArn = local.acme_endpoint_arn
    DomainName      = each.key
    Tags            = [for key, value in local.tags : { Key = key, Value = value }]

    PrevalidationOptions = {
      DnsPrevalidation = merge(
        {
          DomainScope = {
            ExactDomain = each.value.exact ? "ENABLED" : "DISABLED"
            Subdomains  = each.value.subdomains ? "ENABLED" : "DISABLED"
            Wildcards   = each.value.wildcards ? "ENABLED" : "DISABLED"
          }
        },
        { for id in each.value.zone_id[*] : "HostedZoneId" => id },
      )
    }
  })

  lifecycle {
    replace_triggered_by = [terraform_data.acme_domain[each.key]]
  }
}

resource "aws_iam_role" "acme_client" {
  for_each = local.acme_own_roles

  name                 = "${trimsuffix(substr(local.acme_role_names[each.key], 0, 57), "-")}-${substr(sha256("${local.acme_role_names[each.key]}${terraform_data.region.output}"), 0, 6)}"
  description          = "Lets the ACME client ${each.key} of ${local.rendered_name} get certificates."
  permissions_boundary = var.permissions_boundary_arn
  tags                 = merge(local.tags, { Name = local.acme_role_names[each.key] })

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "acm-acme.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession", "sts:SetSourceIdentity"]
      Condition = { StringLikeIfExists = { "sts:SourceIdentity" = "acm-acme-*" } }
    }]
  })
}

resource "aws_iam_role_policy" "acme_client" {
  for_each = local.acme_own_roles

  name = "certificates"
  role = aws_iam_role.acme_client[each.key].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid      = "Issue"
        Effect   = "Allow"
        Action   = "acm:RequestCertificate"
        Resource = local.acme_certificates
        Condition = {
          StringEquals              = { "acm:CertificateKeyPairOrigin" = "ACME" }
          "ForAllValues:StringLike" = { "acm:DomainNames" = local.acme_client_names[each.key] }
        }
      }],
      [for tags in [var.acme.certificate_tags] : {
        Sid       = "Tag"
        Effect    = "Allow"
        Action    = "acm:AddTagsToCertificate"
        Resource  = local.acme_certificates
        Condition = { StringEquals = { "acm:CertificateKeyPairOrigin" = "ACME" } }
      } if length(tags) > 0],
      [for revoke in [each.value.can_revoke] : {
        Sid       = "Revoke"
        Effect    = "Allow"
        Action    = "acm:RevokeCertificate"
        Resource  = local.acme_certificates
        Condition = { StringEquals = { "acm:CertificateKeyPairOrigin" = "ACME" } }
      } if revoke],
    )
  })
}

resource "aws_iam_role_policy_attachment" "acme_client" {
  for_each = local.acme_role_policies

  role       = aws_iam_role.acme_client[each.value.client].name
  policy_arn = each.value.arn
}

resource "terraform_data" "acme_client" {
  for_each = local.acme_clients

  input = {
    endpoint_arn       = local.acme_endpoint_arn
    role_arn           = local.acme_role_arns[each.key]
    expires_after_days = each.value.expires_after_days
    credential_version = each.value.credential_version
  }
}

resource "aws_cloudcontrolapi_resource" "acme_client" {
  for_each = local.acme_clients

  type_name = "AWS::CertificateManager::AcmeExternalAccountBinding"

  desired_state = jsonencode(merge(
    {
      AcmeEndpointArn = local.acme_endpoint_arn
      RoleArn         = local.acme_role_arns[each.key]
      Tags            = [for key, value in merge(local.tags, { Name = "${local.rendered_name}-${each.key}" }) : { Key = key, Value = value }]
    },
    { for days in [each.value.expires_after_days] : "Expiration" => { Type = "DAYS", Value = days } if days > 0 },
  ))

  depends_on = [aws_iam_role_policy.acme_client, aws_iam_role_policy_attachment.acme_client]

  lifecycle {
    replace_triggered_by = [terraform_data.acme_client[each.key]]
  }
}
