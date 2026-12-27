locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  services = {
    for name, on in merge({
      for name in [
        "Aurora", "CloudFormation", "DSQL", "DocumentDB", "DynamoDB", "EBS", "EC2", "EFS", "EKS", "FSx", "Neptune", "RDS", "Redshift",
        "Redshift Serverless", "S3", "SAP HANA on Amazon EC2", "Storage Gateway", "VirtualMachine",
      ] : name => true
    }, var.services) : name => on if on != null
  }

  full_management = { for name, on in merge({ DynamoDB = true, EFS = true }, var.full_management) : name => on if on != null }
}
