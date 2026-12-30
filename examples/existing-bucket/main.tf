# A management (or standalone) account with an S3 bucket it already has: the role, and the FOCUS 1.2
# and carbon emissions exports delivered into that bucket under export_prefix. The module creates no
# bucket and writes no bucket policy, so for a new export the bucket's policy must already allow AWS
# Data Exports to deliver (see the module README). Set export_exists = true to read a FOCUS 1.2
# export the bucket already receives, named in export_name, instead of creating one.
module "costnative" {
  source = "../.."

  trusted_principal_arn = var.trusted_principal_arn
  external_id           = var.external_id
  bucket_name           = var.bucket_name
  bucket_exists         = true
  bucket_region         = var.bucket_region
  export_prefix         = var.export_prefix
  export_exists         = var.export_exists
  export_name           = var.export_name
}

output "credentials" {
  value = module.costnative.credentials
}

output "settings" {
  value = module.costnative.settings
}
