run "setup_function" {
  override_resource {
    target = aws_cloudformation_stack.function
    values = { outputs = { Arn = "arn:aws:lambda:us-east-1:111122223333:function:sandbox" } }
  }
}
