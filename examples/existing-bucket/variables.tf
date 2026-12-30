variable "trusted_principal_arn" {
  description = "The Costnative role to trust, from principal_arn of data.costnative_provider_trust_identity with provider_key = \"aws\"."
  type        = string
}

variable "external_id" {
  description = "Your Costnative organization's external ID, from external_id of data.costnative_provider_trust_identity with provider_key = \"aws\"."
  type        = string
}

variable "bucket_name" {
  description = "The bucket you already have, in this account."
  type        = string
}

variable "bucket_region" {
  description = "The region of that bucket."
  type        = string
}

variable "export_prefix" {
  description = "The prefix the exports are delivered under in that bucket."
  type        = string
  default     = "costnative"
}

variable "export_exists" {
  description = "true to read a FOCUS 1.2 export the bucket already receives instead of creating one."
  type        = bool
  default     = false
}

variable "export_name" {
  description = "The FOCUS 1.2 export to create, or the one the bucket already receives. Null names the one to create costnative-focus."
  type        = string
  default     = null
}
