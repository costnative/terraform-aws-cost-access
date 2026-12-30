variable "trusted_principal_arn" {
  description = "The Costnative role to trust, from principal_arn of data.costnative_provider_trust_identity with provider_key = \"aws\"."
  type        = string
}

variable "external_id" {
  description = "Your Costnative organization's external ID, from external_id of data.costnative_provider_trust_identity with provider_key = \"aws\"."
  type        = string
}
