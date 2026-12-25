resource "aws_bedrock_use_case_for_model_access" "this" {
  count = nonsensitive(var.use_case == null) ? 0 : 1

  form_data = local.use_case_json

  lifecycle {
    ignore_changes = [form_data]

    postcondition {
      condition     = try(jsonencode({ for key in keys(jsondecode(local.use_case_json)) : key => jsondecode(self.form_data)[key] }) == local.use_case_json, false)
      error_message = "use_case differs from the form that AWS has for this account. Terraform cannot change a sent form. Set use_case to what AWS has (aws bedrock get-use-case-for-model-access), or to null: the form then stays in AWS."
    }
  }
}

resource "aws_bedrock_foundation_model_agreement" "this" {
  for_each = var.model_agreements

  model_id    = each.key
  offer_token = length(data.aws_bedrock_foundation_model_agreement_offers.this[each.key].offers) == 1 ? data.aws_bedrock_foundation_model_agreement_offers.this[each.key].offers[0].offer_token : "none"

  lifecycle {
    ignore_changes = [offer_token]

    postcondition {
      condition     = self.offer_token == null || self.offer_token != "none"
      error_message = "AWS has ${length(data.aws_bedrock_foundation_model_agreement_offers.this[each.key].offers)} public offers for the model ${each.key}, and this module accepts only a single one. With 0 the model needs no agreement: remove it from model_agreements. With more, choose one by hand, see the README."
    }
  }

  depends_on = [aws_bedrock_use_case_for_model_access.this]
}
