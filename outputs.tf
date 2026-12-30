# The field names are the contract Costnative validates against: the credential fields it requires
# of an AWS connection and the optional settings it accepts.
# Renaming one here breaks every connection made with this module, and Costnative's own build checks
# both. Neither authenticates: access comes from the role's trust in Costnative's principal
# and your organization's external ID, which Costnative adds itself.
locals {
  credentials = {
    role_arn = aws_iam_role.costnative.arn
  }

  settings = local.create_export ? {
    export_bucket               = local.bucket_name
    export_bucket_region        = var.bucket_region
    export_prefix               = var.export_prefix
    export_name                 = local.export_name
    carbon_export_name          = local.create_carbon_export ? local.carbon_export_name : null
    bedrock_export_name         = local.create_bedrock_caller_export ? local.bedrock_caller_export_name : null
    container_split_export_name = local.create_container_split_export ? local.container_split_export_name : null
  } : {}

  # A setting the module did not create is left out rather than sent empty.
  stated_settings = { for key, value in local.settings : key => value if value != null }
}

# Outputs a connection reads wait for every grant, so a costnative_connection reading one is made only
# once Costnative can read what it names.
output "credentials" {
  description = "Credential fields for costnative_connection."
  value       = local.credentials

  depends_on = [
    aws_iam_role_policy.costnative_cost_read,
    aws_iam_role_policy.costnative_cloudwatch_read,
    aws_iam_role_policy.costnative_export_read,
    aws_s3_bucket_policy.export,
    aws_bcmdataexports_export.focus,
    aws_bcmdataexports_export.carbon,
    aws_bcmdataexports_export.container_split,
    aws_bcmdataexports_export.bedrock_callers,
  ]
}

output "settings" {
  description = "Settings for costnative_connection: where the exports land. Empty when create_cost_export is false."
  value       = local.stated_settings

  depends_on = [
    aws_iam_role_policy.costnative_cost_read,
    aws_iam_role_policy.costnative_cloudwatch_read,
    aws_iam_role_policy.costnative_export_read,
    aws_s3_bucket_policy.export,
    aws_bcmdataexports_export.focus,
    aws_bcmdataexports_export.carbon,
    aws_bcmdataexports_export.container_split,
    aws_bcmdataexports_export.bedrock_callers,
  ]
}

output "connection_json" {
  description = "The connection's credentials and settings as JSON, to paste into Costnative or to read the values from."
  value       = jsonencode({ credentials = local.credentials, settings = local.stated_settings })

  depends_on = [
    aws_iam_role_policy.costnative_cost_read,
    aws_iam_role_policy.costnative_cloudwatch_read,
    aws_iam_role_policy.costnative_export_read,
    aws_s3_bucket_policy.export,
    aws_bcmdataexports_export.focus,
    aws_bcmdataexports_export.carbon,
    aws_bcmdataexports_export.container_split,
    aws_bcmdataexports_export.bedrock_callers,
  ]
}

output "role_arn" {
  description = "ARN of the role Costnative assumes."
  value       = aws_iam_role.costnative.arn
}

output "account_id" {
  description = "Account the role was created in, to confirm you targeted the right one."
  value       = data.aws_caller_identity.current.account_id
}
