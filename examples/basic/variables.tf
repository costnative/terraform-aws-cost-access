variable "trusted_principal_arn" {
  description = "The Costnative role to trust, from principal_arn of data.costnative_provider_trust_identity with provider_key = \"aws\"."
  type        = string
}

variable "external_id" {
  description = "Your Costnative organization's external ID, from external_id of data.costnative_provider_trust_identity with provider_key = \"aws\"."
  type        = string
}

variable "bucket_name" {
  description = "A globally unique name for the export bucket. Null names it costnative-export-<account ID>."
  type        = string
  default     = null
}
