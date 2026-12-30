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
}

run "export_read_covers_only_the_export_prefix" {
  command = apply

  variables {
    bucket_name = "acme-export"
  }

  assert {
    condition = {
      for statement in jsondecode(aws_iam_role_policy.costnative_export_read[0].policy).Statement :
      statement.Sid => {
        actions   = statement.Action
        resource  = statement.Resource
        condition = lookup(statement, "Condition", null)
      }
      } == {
      ExportBucketList = {
        actions   = ["s3:ListBucket"]
        resource  = "arn:aws:s3:::acme-export"
        condition = null
      }
      ExportObjectRead = {
        actions   = ["s3:GetObject"]
        resource  = "arn:aws:s3:::acme-export/costnative/*"
        condition = null
      }
    }
    error_message = "The role must read objects only under costnative/ and list the bucket itself, with no condition on either."
  }

  assert {
    condition     = aws_bcmdataexports_export.focus[0].export[0].destination_configurations[0].s3_destination[0].s3_prefix == output.settings.export_prefix
    error_message = "The export must be written under the prefix the settings output reports, which the policy reads."
  }

  assert {
    condition     = output.settings.export_prefix == "costnative"
    error_message = "The export prefix must stay costnative, the backend's default."
  }
}

run "focus_export_selects_every_column_the_reader_needs" {
  command = apply

  variables {
    bucket_name = "acme-export"
  }

  assert {
    condition = (
      startswith(aws_bcmdataexports_export.focus[0].export[0].data_query[0].query_statement, "SELECT ")
      && endswith(aws_bcmdataexports_export.focus[0].export[0].data_query[0].query_statement, " FROM FOCUS_1_2_AWS")
    )
    error_message = "The FOCUS export must select columns from FOCUS_1_2_AWS, the table Costnative's reader reads."
  }

  # Split into whole items so that BilledCostX does not pass for BilledCost.
  assert {
    condition = alltrue([
      for column in [
        "BilledCost", "BillingAccountId", "BillingCurrency", "ChargeCategory", "ChargePeriodEnd",
        "ChargePeriodStart", "EffectiveCost", "ListCost", "ServiceName", "SubAccountId",
      ] :
      contains(
        split(", ", trimsuffix(trimprefix(aws_bcmdataexports_export.focus[0].export[0].data_query[0].query_statement, "SELECT "), " FROM FOCUS_1_2_AWS")),
        column,
      )
    ])
    error_message = "The FOCUS export must select every column AwsFocusExportReader.RequiredColumns lists: the reader refuses a delivery missing one, days after a green connect."
  }

  assert {
    condition     = aws_bcmdataexports_export.focus[0].export[0].data_query[0].table_configurations.FOCUS_1_2_AWS.TIME_GRANULARITY == "DAILY"
    error_message = "The FOCUS export must be daily unless time_granularity asks for hours."
  }

  assert {
    condition = (
      aws_bcmdataexports_export.focus[0].export[0].destination_configurations[0].s3_destination[0].s3_output_configurations[0].overwrite == "OVERWRITE_REPORT"
      && aws_bcmdataexports_export.focus[0].export[0].destination_configurations[0].s3_destination[0].s3_output_configurations[0].output_type == "CUSTOM"
      && contains(["TEXT_OR_CSV/GZIP", "PARQUET/PARQUET"], join("/", [
        aws_bcmdataexports_export.focus[0].export[0].destination_configurations[0].s3_destination[0].s3_output_configurations[0].format,
        aws_bcmdataexports_export.focus[0].export[0].destination_configurations[0].s3_destination[0].s3_output_configurations[0].compression,
      ]))
    )
    error_message = "The FOCUS export must overwrite one CUSTOM report as gzip CSV or Parquet, the only deliveries Costnative's reader reads."
  }
}

run "an_hourly_focus_export_is_created_when_asked_for" {
  command = apply

  variables {
    bucket_name      = "acme-export"
    time_granularity = "HOURLY"
  }

  assert {
    condition     = aws_bcmdataexports_export.focus[0].export[0].data_query[0].table_configurations.FOCUS_1_2_AWS.TIME_GRANULARITY == "HOURLY"
    error_message = "time_granularity = HOURLY must create an hourly FOCUS export."
  }
}

run "a_member_account_gets_the_role_alone" {
  command = apply

  variables {
    create_cost_export            = false
    create_container_split_export = true
  }

  assert {
    condition     = length(aws_iam_role_policy.costnative_export_read) == 0 && length(aws_s3_bucket.export) == 0
    error_message = "Without a cost export the module must create no bucket and grant no S3 read."
  }

  assert {
    condition = alltrue([
      length(aws_bcmdataexports_export.focus) == 0,
      length(aws_bcmdataexports_export.carbon) == 0,
      length(aws_bcmdataexports_export.bedrock_callers) == 0,
      length(aws_bcmdataexports_export.container_split) == 0,
      length(output.settings) == 0,
    ])
    error_message = "A member account must get no export and no settings: the management account's exports cover it."
  }

  assert {
    condition     = jsondecode(output.connection_json) == { credentials = { role_arn = output.role_arn }, settings = {} }
    error_message = "connection_json must carry empty settings for a member account."
  }
}

run "carbon_export_lands_beside_the_focus_export" {
  command = apply

  variables {
    bucket_name   = "acme-export"
    bucket_region = "eu-central-1"
  }

  assert {
    condition = alltrue([
      for field in ["s3_bucket", "s3_prefix", "s3_region"] :
      aws_bcmdataexports_export.carbon[0].export[0].destination_configurations[0].s3_destination[0][field] == aws_bcmdataexports_export.focus[0].export[0].destination_configurations[0].s3_destination[0][field]
    ])
    error_message = "The carbon export must land in the FOCUS export's bucket, region and prefix, where the role already reads."
  }

  assert {
    condition     = aws_bcmdataexports_export.carbon[0].export[0].destination_configurations[0].s3_destination[0].s3_output_configurations[0].format == "PARQUET"
    error_message = "The carbon export must be Parquet, the format Costnative's carbon reader reads."
  }

  assert {
    condition = aws_bcmdataexports_export.carbon[0].export[0].data_query[0].query_statement == join("", [
      "SELECT last_refresh_timestamp, usage_period_start, usage_period_end, location, model_version, ",
      "payer_account_id, usage_account_id, product_code, region_code, ",
      "total_lbm_emissions_value, total_lbm_emissions_unit, total_mbm_emissions_value, total_mbm_emissions_unit, ",
      "total_scope_1_emissions_value, total_scope_1_emissions_unit, ",
      "total_scope_2_lbm_emissions_value, total_scope_2_lbm_emissions_unit, ",
      "total_scope_2_mbm_emissions_value, total_scope_2_mbm_emissions_unit, ",
      "total_scope_3_lbm_emissions_value, total_scope_3_lbm_emissions_unit, ",
      "total_scope_3_mbm_emissions_value, total_scope_3_mbm_emissions_unit FROM CARBON_EMISSIONS",
    ])
    error_message = "The carbon export must select every one of the 23 CARBON_EMISSIONS columns."
  }

  assert {
    condition     = try(length(aws_bcmdataexports_export.carbon[0].export[0].data_query[0].table_configurations), 0) == 0
    error_message = "CARBON_EMISSIONS has no table configurations; sending one fails the export."
  }

  assert {
    condition     = aws_bcmdataexports_export.carbon[0].export[0].name == "costnative-carbon" && output.settings.carbon_export_name == "costnative-carbon"
    error_message = "The carbon export must default to costnative-carbon and report its name in the settings output."
  }
}

run "create_carbon_export_false_creates_no_carbon_export" {
  command = apply

  variables {
    bucket_name          = "acme-export"
    create_carbon_export = false
  }

  assert {
    condition     = length(aws_bcmdataexports_export.carbon) == 0 && length(aws_bcmdataexports_export.focus) == 1
    error_message = "create_carbon_export = false must skip the carbon export and keep the FOCUS one."
  }

  assert {
    condition     = !contains(keys(output.settings), "carbon_export_name")
    error_message = "Without a carbon export the settings output must not name one."
  }
}

run "a_focus_export_named_like_the_carbon_export_is_refused" {
  command = plan

  variables {
    bucket_name = "acme-export"
    export_name = "costnative-carbon"
  }

  expect_failures = [aws_bcmdataexports_export.carbon]
}

run "bedrock_caller_export_lands_beside_the_focus_export" {
  command = apply

  variables {
    bucket_name   = "acme-export"
    bucket_region = "eu-central-1"
  }

  assert {
    condition = alltrue([
      for field in ["s3_bucket", "s3_prefix", "s3_region"] :
      aws_bcmdataexports_export.bedrock_callers[0].export[0].destination_configurations[0].s3_destination[0][field] == aws_bcmdataexports_export.focus[0].export[0].destination_configurations[0].s3_destination[0][field]
    ])
    error_message = "The Bedrock caller export must land in the FOCUS export's bucket, region and prefix, where the role already reads."
  }

  assert {
    condition = (
      aws_bcmdataexports_export.bedrock_callers[0].export[0].destination_configurations[0].s3_destination[0].s3_output_configurations[0].format == "TEXT_OR_CSV"
      && aws_bcmdataexports_export.bedrock_callers[0].export[0].destination_configurations[0].s3_destination[0].s3_output_configurations[0].compression == "GZIP"
      && aws_bcmdataexports_export.bedrock_callers[0].export[0].destination_configurations[0].s3_destination[0].s3_output_configurations[0].overwrite == "OVERWRITE_REPORT"
    )
    error_message = "The Bedrock caller export must be delivered as the FOCUS export is: gzip CSV, overwritten."
  }

  assert {
    condition = aws_bcmdataexports_export.bedrock_callers[0].export[0].data_query[0].query_statement == join("", [
      "SELECT line_item_usage_start_date, line_item_usage_account_id, line_item_product_code, ",
      "line_item_usage_type, line_item_operation, line_item_line_item_type, line_item_unblended_cost, ",
      "line_item_resource_id, line_item_iam_principal, tags FROM COST_AND_USAGE_REPORT ",
      "WHERE line_item_product_code IN ('AmazonBedrock', 'AmazonBedrockService', 'AmazonBedrockFoundationModels')",
    ])
    error_message = "The Bedrock caller export must select the caller columns of Bedrock's three model offers only."
  }

  assert {
    condition = jsonencode(aws_bcmdataexports_export.bedrock_callers[0].export[0].data_query[0].table_configurations) == jsonencode({
      COST_AND_USAGE_REPORT = {
        INCLUDE_IAM_PRINCIPAL_DATA            = "TRUE"
        INCLUDE_MANUAL_DISCOUNT_COMPATIBILITY = "FALSE"
        INCLUDE_RESOURCES                     = "TRUE"
        INCLUDE_SPLIT_COST_ALLOCATION_DATA    = "FALSE"
        TIME_GRANULARITY                      = "DAILY"
      }
    })
    error_message = "The Bedrock caller export must be daily with caller identity and resource IDs, which cannot be added once the export exists."
  }

  assert {
    condition     = aws_bcmdataexports_export.bedrock_callers[0].export[0].name == "costnative-bedrock-callers" && output.settings.bedrock_export_name == "costnative-bedrock-callers"
    error_message = "The Bedrock caller export must default to costnative-bedrock-callers and report its name in the settings output."
  }
}

run "create_bedrock_caller_export_false_creates_no_bedrock_caller_export" {
  command = apply

  variables {
    bucket_name                  = "acme-export"
    create_bedrock_caller_export = false
  }

  assert {
    condition     = length(aws_bcmdataexports_export.bedrock_callers) == 0 && length(aws_bcmdataexports_export.focus) == 1 && length(aws_bcmdataexports_export.carbon) == 1
    error_message = "create_bedrock_caller_export = false must skip the Bedrock caller export and keep the FOCUS and carbon ones."
  }

  assert {
    condition     = !contains(keys(output.settings), "bedrock_export_name")
    error_message = "Without a Bedrock caller export the settings output must not name one."
  }
}

run "a_focus_export_named_like_the_bedrock_caller_export_is_refused" {
  command = plan

  variables {
    bucket_name = "acme-export"
    export_name = "costnative-bedrock-callers"
  }

  expect_failures = [aws_bcmdataexports_export.bedrock_callers]
}

run "connection_json_holds_the_credentials_and_the_settings" {
  command = apply

  variables {
    bucket_name = "acme-export"
  }

  assert {
    condition = jsondecode(output.connection_json) == {
      credentials = { for key, value in output.credentials : key => value }
      settings    = { for key, value in output.settings : key => value }
    }
    error_message = "connection_json must be one object with exactly the credentials and the settings a connection stores."
  }
}
