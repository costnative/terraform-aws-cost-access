mock_provider "aws" {
  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws"
    }
  }

  override_data {
    target = data.aws_region.current
    values = {
      region = "us-east-1"
    }
  }
}

variables {
  trusted_principal_arn = "arn:aws:iam::123456789012:role/costnative-connector"
  external_id           = "cf-0123456789abcdef0123456789abcdef"
  bucket_name           = "acme-finops"
  bucket_exists         = true
  bucket_region         = "eu-central-1"
  export_prefix         = "finops/costnative"
}

run "the_role_trusts_only_the_connector_with_the_external_id" {
  command = apply

  assert {
    condition = jsondecode(aws_iam_role.costnative.assume_role_policy) == {
      Version = "2012-10-17"
      Statement = [{
        Sid       = "AssumeRole"
        Effect    = "Allow"
        Principal = { AWS = var.trusted_principal_arn }
        Action    = "sts:AssumeRole"
        Condition = {
          StringEquals = { "sts:ExternalId" = var.external_id }
        }
      }]
    }
    error_message = "The role must trust only Costnative's connector role, only for sts:AssumeRole, and only with StringEquals on the organization's external ID: anything wider lets the connector assume it for another organization, or lets someone outside Costnative assume it."
  }
}

# Terraform spreads a sensitive input to the whole policy it stands in, and the plan then hides who may
# assume the role, which is what a reviewer has to read.
run "a_plan_shows_who_may_assume_the_role" {
  command = plan

  assert {
    condition     = !issensitive(aws_iam_role.costnative.assume_role_policy)
    error_message = "The trust policy must be readable in a plan: no input that stands in it may be sensitive."
  }
}
