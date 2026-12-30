# A member account of an AWS Organization whose management account you do not connect to Costnative:
# only the role, with no bucket and no export, and Costnative reads the account's cost from Cost
# Explorer. A member of a management account you do connect is covered by that connection, and
# Costnative refuses a second one for it.
module "costnative" {
  source = "../.."

  trusted_principal_arn = var.trusted_principal_arn
  external_id           = var.external_id
  create_cost_export    = false
}

output "credentials" {
  value = module.costnative.credentials
}
