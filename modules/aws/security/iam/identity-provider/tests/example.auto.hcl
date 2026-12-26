variables {
  okta_metadata = format("<EntityDescriptor xmlns=\"urn:oasis:names:tc:SAML:2.0:metadata\" entityID=\"https://login.example.com\">%1000s</EntityDescriptor>", "")
}
