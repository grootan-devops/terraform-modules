override_resource {
  target = module.security_monitoring.aws_oam_sink.this
  values = { arn = "arn:aws:oam:us-east-1:999988887777:sink/1123abcd-1234-5678-90ab-cdef01234567" }
}
