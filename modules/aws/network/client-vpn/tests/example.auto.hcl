variables {
  zone_id                      = "Z0123456789ABCDEFGHIJ"
  saml_metadata                = format("<EntityDescriptor xmlns=\"urn:oasis:names:tc:SAML:2.0:metadata\" entityID=\"https://login.example.com/%s\">%1000s</EntityDescriptor>", "vpn", "")
  self_service_saml_metadata   = format("<EntityDescriptor xmlns=\"urn:oasis:names:tc:SAML:2.0:metadata\" entityID=\"https://login.example.com/%s\">%1000s</EntityDescriptor>", "portal", "")
  directory_id                 = "d-0123456789"
  client_certificate_chain_arn = "arn:aws:acm:eu-central-1:111122223333:certificate/0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f"
}

override_resource {
  target = module.client_vpn_hub.aws_ec2_client_vpn_endpoint.this
  values = { transit_gateway_configuration = { transit_gateway_attachment_id = "tgw-attach-1123456789abcdef0" } }
}

override_resource {
  target = module.connection_check.aws_lambda_function.pipeline
  values = { arn = "arn:aws:lambda:eu-central-1:111122223333:function:AWSClientVPN-platform-prod-check" }
}
