override_data {
  target = module.email_ireland.data.aws_cloudcontrolapi_resource.identity
  values = { properties = "{\"DkimDNSTokenName1\":\"four._domainkey.shop.example.com\",\"DkimDNSTokenName2\":\"five._domainkey.shop.example.com\",\"DkimDNSTokenName3\":\"six._domainkey.shop.example.com\",\"DkimDNSTokenValue1\":\"four.dkim.eu-west-1.amazonses.com\",\"DkimDNSTokenValue2\":\"five.dkim.eu-west-1.amazonses.com\",\"DkimDNSTokenValue3\":\"six.dkim.eu-west-1.amazonses.com\"}" }
}
