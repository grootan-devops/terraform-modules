data "aws_caller_identity" "current" {}

# Read from the management account. The data source works from a member account too; the
# precondition on the account resource refuses to run anywhere else.
data "aws_organizations_organization" "this" {}
