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
}

run "the_longest_names_each_input_allows_are_accepted" {
  command = plan

  variables {
    trusted_principal_arn = "arn:aws-us-gov:iam::123456789012:role/service-role/costnative-connector"
    bucket_name           = join("", ["a", join("", [for i in range(61) : "b"]), "c"])
    name                  = join("", [for i in range(43) : "r"])
    export_name           = join("", [for i in range(128) : "f"])
  }

  assert {
    condition = alltrue([
      length(aws_iam_role.costnative.name) == 43,
      length(aws_s3_bucket.export[0].bucket) == 63,
      length(aws_bcmdataexports_export.focus[0].export[0].name) == 128,
    ])
    error_message = "A 43-character name, a 63-character bucket name and a 128-character export name are within AWS's limits and must be accepted as given."
  }
}

run "the_longest_name_still_makes_a_valid_bucket_name" {
  command = plan

  variables {
    bucket_name = null
    name        = join("", [for i in range(43) : "r"])
  }

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "123456789012"
    }
  }

  assert {
    condition     = length(aws_s3_bucket.export[0].bucket) == 63 && endswith(aws_s3_bucket.export[0].bucket, "-export-123456789012")
    error_message = "The longest name must leave the bucket the module names within S3's 63 characters."
  }
}

run "an_external_id_not_issued_by_costnative_is_refused" {
  command = plan

  variables {
    external_id = "cf-123"
  }

  expect_failures = [var.external_id]
}

run "an_external_id_in_upper_case_is_refused" {
  command = plan

  variables {
    external_id = "cf-0123456789ABCDEF0123456789ABCDEF"
  }

  expect_failures = [var.external_id]
}

run "a_principal_that_is_not_a_role_is_refused" {
  command = plan

  variables {
    trusted_principal_arn = "*"
  }

  expect_failures = [var.trusted_principal_arn]
}

run "a_user_principal_is_refused" {
  command = plan

  variables {
    trusted_principal_arn = "arn:aws:iam::123456789012:user/costnative-connector"
  }

  expect_failures = [var.trusted_principal_arn]
}

run "a_bucket_name_with_upper_case_is_refused" {
  command = plan

  variables {
    bucket_name = "Acme-Finops"
  }

  expect_failures = [var.bucket_name]
}

run "a_bucket_name_over_63_characters_is_refused" {
  command = plan

  variables {
    bucket_name = join("", [for i in range(64) : "b"])
  }

  expect_failures = [var.bucket_name]
}

run "a_bucket_name_under_3_characters_is_refused" {
  command = plan

  variables {
    bucket_name = "ab"
  }

  expect_failures = [var.bucket_name]
}

run "a_name_over_43_characters_is_refused" {
  command = plan

  variables {
    name = join("", [for i in range(44) : "r"])
  }

  expect_failures = [var.name]
}

run "an_empty_name_is_refused" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "a_name_in_upper_case_is_refused" {
  command = plan

  variables {
    name = "Costnative"
  }

  expect_failures = [var.name]
}

run "a_name_starting_with_a_hyphen_is_refused" {
  command = plan

  variables {
    name = "-costnative"
  }

  expect_failures = [var.name]
}

# Every input with a default that is not null refuses null, so null falls back to the default rather than
# reaching a condition as an unknown answer.
run "null_switches_and_tags_take_their_defaults" {
  command = plan

  variables {
    create_cost_export            = null
    bucket_exists                 = null
    export_exists                 = null
    create_carbon_export          = null
    create_bedrock_caller_export  = null
    create_container_split_export = null
    grant_cloudwatch_metrics      = null
    tags                          = null
    bucket_force_destroy          = null
    bucket_region                 = null
    export_prefix                 = null
    time_granularity              = null
  }

  assert {
    condition = alltrue([
      length(aws_s3_bucket.export) == 1,
      length(aws_bcmdataexports_export.focus) == 1,
      length(aws_bcmdataexports_export.carbon) == 1,
      length(aws_bcmdataexports_export.bedrock_callers) == 1,
      length(aws_bcmdataexports_export.container_split) == 0,
      length(aws_iam_role_policy.costnative_cloudwatch_read) == 0,
      aws_s3_bucket.export[0].force_destroy == false,
      aws_s3_bucket.export[0].region == "us-east-1",
      output.settings.export_prefix == "costnative",
      aws_bcmdataexports_export.focus[0].export[0].data_query[0].table_configurations.FOCUS_1_2_AWS.TIME_GRANULARITY == "DAILY",
    ])
    error_message = "A null input must read as its default."
  }
}

run "an_export_name_with_a_slash_is_refused" {
  command = plan

  variables {
    export_name = "finops/focus"
  }

  expect_failures = [var.export_name]
}

run "an_empty_export_name_is_refused" {
  command = plan

  variables {
    export_name = ""
  }

  expect_failures = [var.export_name]
}

run "a_monthly_time_granularity_is_refused" {
  command = plan

  variables {
    time_granularity = "MONTHLY"
  }

  expect_failures = [var.time_granularity]
}

run "a_lower_case_time_granularity_is_refused" {
  command = plan

  variables {
    time_granularity = "hourly"
  }

  expect_failures = [var.time_granularity]
}

run "a_focus_export_outside_us_east_1_is_refused" {
  command = plan

  variables {
    create_carbon_export         = false
    create_bedrock_caller_export = false
  }

  override_data {
    target = data.aws_region.current
    values = {
      region = "eu-central-1"
    }
  }

  expect_failures = [aws_bcmdataexports_export.focus]
}

# An existing FOCUS export leaves the carbon export the only one the module creates, so this run
# reaches the carbon export's own region precondition and no other.
run "a_carbon_export_outside_us_east_1_is_refused" {
  command = plan

  variables {
    bucket_exists                = true
    export_exists                = true
    export_name                  = "acme-focus-daily"
    create_bedrock_caller_export = false
  }

  override_data {
    target = data.aws_region.current
    values = {
      region = "eu-central-1"
    }
  }

  expect_failures = [aws_bcmdataexports_export.carbon]
}

# An existing FOCUS export and no carbon export leave the Bedrock caller export the only one the
# module creates, so this run reaches its own region precondition and no other.
run "a_bedrock_caller_export_outside_us_east_1_is_refused" {
  command = plan

  variables {
    bucket_exists        = true
    export_exists        = true
    export_name          = "acme-focus-daily"
    create_carbon_export = false
  }

  override_data {
    target = data.aws_region.current
    values = {
      region = "eu-central-1"
    }
  }

  expect_failures = [aws_bcmdataexports_export.bedrock_callers]
}

run "a_region_that_is_none_is_refused" {
  command = plan

  variables {
    bucket_region = "eu-central1"
  }

  expect_failures = [var.bucket_region]
}

run "a_region_of_another_partition_is_accepted" {
  command = plan

  variables {
    bucket_region = "us-gov-west-1"
  }

  assert {
    condition     = aws_s3_bucket.export[0].region == "us-gov-west-1"
    error_message = "A region with a longer name must be accepted."
  }
}

run "the_bucket_goes_with_its_files_only_when_asked" {
  command = plan

  variables {
    bucket_force_destroy = true
  }

  assert {
    condition     = aws_s3_bucket.export[0].force_destroy == true
    error_message = "bucket_force_destroy must reach the bucket the module creates."
  }
}
