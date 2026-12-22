# The value is write-only: it is sent to PutSecretValue and never stored in plan or state. Only the
# counter is stored. A counter change replaces this resource, which writes a new AWSCURRENT version;
# a value change without a counter change is not detected.
resource "aws_secretsmanager_secret_version" "this" {
  for_each = var.secret_string_wo_version == null ? toset([]) : toset(["this"])

  secret_id                = aws_secretsmanager_secret.this.id
  secret_string_wo         = var.secret_string_wo
  secret_string_wo_version = var.secret_string_wo_version
}
