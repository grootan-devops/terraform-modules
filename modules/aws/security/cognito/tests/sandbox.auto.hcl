override_resource {
  target = aws_cloudformation_stack.client
  values = { id = "arn:aws:cloudformation:us-east-1:111122223333:stack/client/1", outputs = { Id = "a1b2c3d4e5f6g7h8i9j0k1l2m3" } }
}
