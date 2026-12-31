override_resource {
  target = module.acme.aws_cloudcontrolapi_resource.acme_endpoint
  values = {
    id         = "arn:aws:acm:eu-west-1:111122223333:acme-endpoint/0a1b2c3d-1111-4222-8333-444455556666"
    properties = "{\"EndpointUrl\":\"https://acm-acme-enroll.eu-west-1.api.aws/0a1b2c3d-1111-4222-8333-444455556666/directory\"}"
  }
}
