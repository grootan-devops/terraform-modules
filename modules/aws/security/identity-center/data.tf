# Reads the Identity Center instance in the provider's Region when the caller does not pass
# instance_arn. An organization has at most one instance, in its home Region.
data "aws_ssoadmin_instances" "this" {
  count = var.instance_arn == null ? 1 : 0

  lifecycle {
    postcondition {
      condition     = length(self.arns) == 1
      error_message = "instance_arn is null, so the module looks up the IAM Identity Center instance in the provider's Region. The lookup returned ${length(self.arns)} instances; exactly 1 is required. Run the module in the instance's home Region, or pass instance_arn."
    }
  }
}
