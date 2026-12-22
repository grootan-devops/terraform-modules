# The canary's execution role is built by security/iam/role. Canaries run on Lambda, so the role
# trusts lambda.amazonaws.com. The trust is scoped by source account, not by canary ARN, because the
# canary depends on this role and a canary ARN in the trust would create a cycle.
module "execution_role" {
  source = "../../../security/iam/role"

  application      = var.application
  environment      = var.environment
  name             = "${var.name}-canary"
  trusted_services = ["lambda.amazonaws.com"]

  trust_conditions = {
    "lambda.amazonaws.com" = {
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
  }

  inline_policies = {
    canary = { json = data.aws_iam_policy_document.execution.json }
  }

  tags = var.tags
}
