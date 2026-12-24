locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  services = merge({
    for name in [
      "Aurora", "CloudFormation", "DSQL", "DocumentDB", "DynamoDB", "EBS", "EC2", "EFS", "FSx", "Neptune", "RDS", "Redshift",
      "Redshift Serverless", "S3", "SAP HANA on Amazon EC2", "Storage Gateway", "VirtualMachine",
    ] : name => true
  }, var.services)

  full_management = merge({ CloudFormation = true, DSQL = true, DynamoDB = true, EFS = true }, var.full_management)
}
