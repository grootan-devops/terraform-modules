# Always created: every other resource in the module needs Security Hub CSPM enabled in this
# account and Region. Default standards are off; the caller names standards explicitly.
resource "aws_securityhub_account" "this" {
  enable_default_standards  = var.account.enable_default_standards
  auto_enable_controls      = var.account.auto_enable_controls
  control_finding_generator = var.account.control_finding_generator
}
