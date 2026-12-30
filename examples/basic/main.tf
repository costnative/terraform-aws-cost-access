# A management (or standalone) account: the role, the export bucket, the FOCUS 1.2 export and the
# carbon emissions export.
# In your own configuration, read both Costnative values from the costnative_provider_trust_identity
# data source instead of variables (see the module README).
module "costnative" {
  source = "../.."

  trusted_principal_arn = var.trusted_principal_arn
  external_id           = var.external_id
  bucket_name           = var.bucket_name
}

output "credentials" {
  value = module.costnative.credentials
}

output "settings" {
  value = module.costnative.settings
}
