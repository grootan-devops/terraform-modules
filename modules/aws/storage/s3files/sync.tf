resource "aws_s3files_synchronization_configuration" "this" {
  for_each = var.synchronization.create ? {
    this = var.synchronization
  } : {}

  file_system_id = aws_s3files_file_system.this.id

  dynamic "import_data_rule" {
    for_each = each.value.import_rules

    content {
      prefix         = import_data_rule.value.prefix
      size_less_than = import_data_rule.value.size_less_than
      trigger        = import_data_rule.value.trigger
    }
  }

  expiration_data_rule {
    days_after_last_access = each.value.expiration_days_after_last_access
  }
}
