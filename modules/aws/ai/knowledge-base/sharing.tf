resource "aws_cloudcontrolapi_resource" "policy" {
  count = length(var.shared_with) > 0 ? 1 : 0

  type_name = "AWS::Bedrock::KnowledgeBasePolicy"

  desired_state = jsonencode({
    KnowledgeBaseId = aws_bedrockagent_knowledge_base.this.id
    PolicyDocument = {
      Version = "2012-10-17"
      Statement = [
        for label, share in var.shared_with : {
          Sid       = label
          Effect    = "Allow"
          Principal = { AWS = share.role_arn }
          Action    = concat(["bedrock:Retrieve"], share.read_documents ? ["bedrock:CheckIngestedDocumentAcl", "bedrock:GetDocumentContent"] : [])
          Resource  = aws_bedrockagent_knowledge_base.this.arn
        }
      ]
    }
  })

  lifecycle {
    replace_triggered_by = [aws_bedrockagent_knowledge_base.this.id]

    precondition {
      condition     = local.partition != "aws-us-gov"
      error_message = "shared_with does not work in GovCloud: AWS::Bedrock::KnowledgeBasePolicy does not exist there."
    }
  }
}
