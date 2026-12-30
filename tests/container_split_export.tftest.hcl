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

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "123456789012"
    }
  }
}

variables {
  trusted_principal_arn = "arn:aws:iam::123456789012:role/costnative-connector"
  external_id           = "cf-0123456789abcdef0123456789abcdef"
  bucket_name           = "acme-finops"
}

# Applied against the mock provider because the next run reads its settings: OpenTofu 1.12 leaves the
# outputs of a planned run unknown to later runs.
run "the_split_export_is_off_by_default" {
  command = apply

  assert {
    condition     = length(aws_bcmdataexports_export.container_split) == 0
    error_message = "The container split export must be created only when create_container_split_export is true."
  }
}

run "the_split_export_lands_beside_the_focus_export_under_its_own_name" {
  command = plan

  variables {
    create_container_split_export = true
    export_prefix                 = "billing"
    export_name                   = "acme-focus"
    # OpenTofu 1.12 resolves a run's output only in a variables block, never in an assert condition.
    settings_without_split_export = run.the_split_export_is_off_by_default.settings
  }

  assert {
    condition     = aws_bcmdataexports_export.container_split[0].export[0].name == "costnative-containers"
    error_message = "The split export must be named <name>-containers, whatever the FOCUS export is called."
  }

  assert {
    condition = alltrue([
      for field in ["s3_bucket", "s3_prefix", "s3_region"] :
      aws_bcmdataexports_export.container_split[0].export[0].destination_configurations[0].s3_destination[0][field] == aws_bcmdataexports_export.focus[0].export[0].destination_configurations[0].s3_destination[0][field]
    ])
    error_message = "The split export must land in the FOCUS export's bucket, prefix and region, which the role already reads."
  }

  assert {
    condition = jsonencode(aws_bcmdataexports_export.container_split[0].export[0].data_query[0].table_configurations) == jsonencode({
      COST_AND_USAGE_REPORT = {
        TIME_GRANULARITY                      = "DAILY"
        INCLUDE_RESOURCES                     = "TRUE"
        INCLUDE_IAM_PRINCIPAL_DATA            = "FALSE"
        INCLUDE_SPLIT_COST_ALLOCATION_DATA    = "TRUE"
        INCLUDE_MANUAL_DISCOUNT_COMPATIBILITY = "FALSE"
      }
    })
    error_message = "The split export must include resource IDs and split cost allocation data, daily."
  }

  assert {
    condition = alltrue([
      for operation in ["EKSPod-EC2", "ECSTask-EC2", "FargatePod", "FargateTask"] :
      strcontains(aws_bcmdataexports_export.container_split[0].export[0].data_query[0].query_statement, "'${operation}'")
    ])
    error_message = "The split export must keep the rows of EKS pods and ECS tasks, on EC2 and on Fargate."
  }

  assert {
    condition     = output.settings.container_split_export_name == "costnative-containers"
    error_message = "The settings must name the split export: without the name Costnative reads export_name plus -k8s, which nothing delivers to."
  }

  assert {
    condition     = setsubtract(keys(output.settings), keys(var.settings_without_split_export)) == toset(["container_split_export_name"])
    error_message = "The split export must add its own name to the settings and nothing else, and leave it out when it is not created."
  }
}

run "a_member_account_creates_no_split_export" {
  command = plan

  variables {
    create_container_split_export = true
    create_cost_export            = false
  }

  assert {
    condition     = length(aws_bcmdataexports_export.container_split) == 0 && length(output.settings) == 0
    error_message = "Without a cost export there is no bucket to deliver the split export to, and no setting may name it."
  }
}

run "a_focus_export_named_like_the_split_export_is_refused" {
  command = plan

  variables {
    create_container_split_export = true
    export_name                   = "costnative-containers"
  }

  expect_failures = [aws_bcmdataexports_export.container_split]
}
