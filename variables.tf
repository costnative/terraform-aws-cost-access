variable "trusted_principal_arn" {
  description = "The Costnative role your role trusts. Read it from principal_arn of data.costnative_provider_trust_identity with provider_key = \"aws\"."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.trusted_principal_arn))
    error_message = "Must be an IAM role ARN."
  }
}

variable "external_id" {
  description = "Your Costnative organization's external ID. Read it from external_id of data.costnative_provider_trust_identity with provider_key = \"aws\"; do not invent one."
  type        = string

  validation {
    condition     = can(regex("^cf-[0-9a-f]{32}$", var.external_id))
    error_message = "Must be the external ID Costnative issued: cf- followed by 32 hex characters."
  }
}

variable "name" {
  description = "Name of the IAM role, and the start of the name of the bucket and of every Data Export the module creates. A role and an export are unique in an AWS account, so a second connection of the same account needs another name."
  type        = string
  default     = "costnative"
  nullable    = false

  # At most 43 characters, because "<name>-export-<account ID>" has to fit S3's 63.
  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,42}$", var.name))
    error_message = "Must be 1 to 43 lower case letters, digits and hyphens, starting with a letter or digit."
  }
}

variable "create_cost_export" {
  description = "true delivers cost through Data Exports, for a management or standalone account: the module creates the bucket and the FOCUS 1.2 export unless bucket_exists and export_exists say you have them, and the exports beside it. Set false in a member account whose management account you do not connect: Costnative reads its cost from Cost Explorer. A member of a management account you do connect needs no connection of its own, and Costnative refuses one."
  type        = bool
  default     = true
  nullable    = false
}

variable "create_carbon_export" {
  description = "true creates the carbon emissions Data Export, named <name>-carbon, beside the FOCUS export when create_cost_export is true. Creating it needs sustainability:GetCarbonFootprintSummary."
  type        = bool
  default     = true
  nullable    = false
}

variable "create_bedrock_caller_export" {
  description = "true creates the Amazon Bedrock caller Data Export (CUR 2.0 with caller identity, Bedrock rows only), named <name>-bedrock-callers, beside the FOCUS export when create_cost_export is true. Costnative reads it to split Bedrock cost by the IAM role or user that called the model."
  type        = bool
  default     = true
  nullable    = false
}

variable "create_container_split_export" {
  description = "true creates a CUR 2.0 Data Export with split cost allocation data, named <name>-containers, beside the FOCUS export when create_cost_export is true, from which Costnative shows Amazon EKS and Amazon ECS cost by cluster, namespace or ECS service. It delivers rows once split cost allocation data is turned on for EKS or ECS in the management account's Cost Management preferences; for ECS, services and tasks also need enableECSManagedTags and the aws:ecs:serviceName cost allocation tag activated. Off by default."
  type        = bool
  default     = false
  nullable    = false
}

variable "grant_cloudwatch_metrics" {
  description = "true grants the role cloudwatch:GetMetricData, which reads every CloudWatch metric in the account; Costnative calls it only for the metrics a member binds to a business metric. Off by default, so a role keeps exactly its cost reads until you opt in."
  type        = bool
  default     = false
  nullable    = false
}

variable "bucket_name" {
  description = "Bucket the exports are delivered to: the name of the one to create, or of the one you already have when bucket_exists is true. Null names the created bucket <name>-export-<account ID>."
  type        = string
  default     = null

  validation {
    condition     = var.bucket_name == null || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.bucket_name))
    error_message = "Must be null or a valid S3 bucket name."
  }
}

variable "bucket_exists" {
  description = "true delivers the exports to bucket_name, a bucket you already have in this account, instead of creating it. The module writes no bucket policy on it: for a new export it must already allow AWS Data Exports to deliver."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.bucket_exists || var.bucket_name != null
    error_message = "bucket_exists needs bucket_name, the bucket you already have."
  }
}

variable "bucket_region" {
  description = "Region of the export bucket. The export itself always runs in us-east-1; an EU region keeps the delivered files in the EU."
  type        = string
  default     = "us-east-1"
  nullable    = false

  # The pattern the CloudFormation template holds the same value to.
  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.bucket_region))
    error_message = "Must be an AWS region, such as eu-central-1."
  }
}

variable "bucket_force_destroy" {
  description = "true lets terraform destroy delete the bucket the module created with the files in it. Left false, destroy stops at a bucket that holds files. Ignored when bucket_exists is true, because the module never deletes a bucket you already had."
  type        = bool
  default     = false
  nullable    = false
}

variable "export_prefix" {
  description = "Prefix the exports are delivered under, and the only one the role may read objects in. Costnative reads s3://<bucket>/<export_prefix>/<export_name>/."
  type        = string
  default     = "costnative"
  nullable    = false

  # The same rule Costnative holds the export_prefix setting to; no "*" means the read grant cannot
  # widen to the whole bucket.
  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*$", var.export_prefix)) && !strcontains(var.export_prefix, "..")
    error_message = "May hold only letters, digits, '-', '_', '.' and '/', and no '..'."
  }
}

variable "export_exists" {
  description = "true reads a FOCUS 1.2 Data Export you already deliver to s3://<bucket_name>/<export_prefix>/<export_name>/ instead of creating one. It needs bucket_exists and export_name, and the export must be FOCUS 1.2 with AWS columns, every column, daily or hourly."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.export_exists || (var.bucket_exists && var.export_name != null)
    error_message = "export_exists reads an export already in a bucket you have: set bucket_exists = true and export_name too."
  }
}

variable "export_name" {
  description = "Name of the FOCUS 1.2 Data Export. Null names it <name>-focus."
  type        = string
  default     = null

  validation {
    condition     = var.export_name == null || can(regex("^[A-Za-z0-9_-]{1,128}$", var.export_name))
    error_message = "Must be null or hold only letters, digits, '-' and '_'."
  }
}

variable "time_granularity" {
  description = "How finely the FOCUS export the module creates prices each line: DAILY, one row per line and day, or HOURLY, one per line and hour, which Costnative can show hour by hour and which holds up to 24 times the rows in the bucket. Ignored when export_exists is true."
  type        = string
  default     = "DAILY"
  nullable    = false

  validation {
    condition     = contains(["DAILY", "HOURLY"], var.time_granularity)
    error_message = "time_granularity must be DAILY or HOURLY."
  }
}

variable "role_path" {
  description = "Path of the IAM role, for an organization whose guardrails require roles under one. The role ARN you give Costnative then reads arn:<partition>:iam::<account>:role/<path><name>."
  type        = string
  default     = "/"
  nullable    = false

  # IAM's own path grammar: printable ASCII but space, between a leading and a trailing slash.
  validation {
    condition     = length(var.role_path) <= 512 && can(regex("^/([!-~]+/)?$", var.role_path))
    error_message = "Must start and end with '/', hold only printable ASCII characters but space, and be at most 512 characters."
  }
}

variable "role_permissions_boundary_arn" {
  description = "ARN of an IAM managed policy to set as the role's permissions boundary, for an organization whose guardrails require one on every role. A boundary only narrows the role: it must allow the role's own read permissions, or Costnative's reads are denied. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.role_permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::([0-9]{12}|aws):policy/.+$", var.role_permissions_boundary_arn))
    error_message = "Must be null or an IAM managed policy ARN: arn:<partition>:iam::<account ID, or aws for an AWS managed policy>:policy/<path><name>."
  }
}

variable "tags" {
  description = "Tags applied to every resource the module creates."
  type        = map(string)
  default     = {}
  nullable    = false
}
