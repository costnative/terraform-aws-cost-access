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

run "the_default_name_names_the_role_the_bucket_and_every_export" {
  command = apply

  variables {
    create_container_split_export = true
  }

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "123456789012"
    }
  }

  assert {
    condition     = aws_iam_role.costnative.name == "costnative"
    error_message = "The role must be called name."
  }

  assert {
    condition = output.settings == {
      export_bucket               = "costnative-export-123456789012"
      export_bucket_region        = "us-east-1"
      export_prefix               = "costnative"
      export_name                 = "costnative-focus"
      carbon_export_name          = "costnative-carbon"
      bedrock_export_name         = "costnative-bedrock-callers"
      container_split_export_name = "costnative-containers"
    }
    error_message = "The bucket and every export must take their names from name."
  }
}

# IAM role and Data Export names are unique in an account, and a bucket name is unique in AWS, so a
# second connection of the account may repeat none of the first's.
run "a_second_name_in_one_account_shares_nothing_with_the_first" {
  command = apply

  variables {
    name                          = "acme-agency"
    create_container_split_export = true
    # OpenTofu 1.12 resolves a run's output only in a variables block, never in an assert condition.
    first_settings = run.the_default_name_names_the_role_the_bucket_and_every_export.settings
  }

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "123456789012"
    }
  }

  assert {
    condition     = aws_iam_role.costnative.name == "acme-agency"
    error_message = "The role must be called name."
  }

  assert {
    condition = length(setintersection(
      [for key, value in output.settings : value if !contains(["export_bucket_region", "export_prefix"], key)],
      [for key, value in var.first_settings : value if !contains(["export_bucket_region", "export_prefix"], key)],
    )) == 0
    error_message = "Two names in one account must share no bucket and no export name, or the second apply fails on a duplicate."
  }

  assert {
    condition     = length(output.settings) == length(var.first_settings) && length(output.settings) == 7
    error_message = "Both connections must name every export."
  }
}

run "by_default_the_role_has_no_boundary_and_sits_at_the_root_path" {
  command = plan

  assert {
    condition     = aws_iam_role.costnative.permissions_boundary == null
    error_message = "Without role_permissions_boundary_arn the role must carry no permissions boundary."
  }

  assert {
    condition     = aws_iam_role.costnative.path == "/"
    error_message = "Without role_path the role must sit at /, where every earlier release put it."
  }
}

run "a_boundary_and_a_path_reach_the_role" {
  command = plan

  variables {
    role_permissions_boundary_arn = "arn:aws:iam::123456789012:policy/guardrails/CostnativeBoundary"
    role_path                     = "/costnative/readers/"
  }

  assert {
    condition     = aws_iam_role.costnative.permissions_boundary == "arn:aws:iam::123456789012:policy/guardrails/CostnativeBoundary"
    error_message = "role_permissions_boundary_arn must be the role's permissions boundary."
  }

  assert {
    condition     = aws_iam_role.costnative.path == "/costnative/readers/"
    error_message = "role_path must be the role's path."
  }
}

run "an_aws_managed_boundary_in_another_partition_is_accepted" {
  command = plan

  variables {
    role_permissions_boundary_arn = "arn:aws-us-gov:iam::aws:policy/ReadOnlyAccess"
  }

  assert {
    condition     = aws_iam_role.costnative.permissions_boundary == "arn:aws-us-gov:iam::aws:policy/ReadOnlyAccess"
    error_message = "An AWS managed policy, in any partition, must be accepted as the boundary."
  }
}

run "a_path_of_512_characters_is_accepted" {
  command = plan

  variables {
    role_path = "/${join("", [for i in range(510) : "a"])}/"
  }

  assert {
    condition     = length(aws_iam_role.costnative.path) == 512
    error_message = "A 512-character path is within IAM's limit and must be accepted."
  }
}

run "a_role_arn_as_the_boundary_is_refused" {
  command = plan

  variables {
    role_permissions_boundary_arn = "arn:aws:iam::123456789012:role/CostnativeBoundary"
  }

  expect_failures = [var.role_permissions_boundary_arn]
}

run "a_bare_policy_name_as_the_boundary_is_refused" {
  command = plan

  variables {
    role_permissions_boundary_arn = "CostnativeBoundary"
  }

  expect_failures = [var.role_permissions_boundary_arn]
}

run "a_boundary_with_a_short_account_id_is_refused" {
  command = plan

  variables {
    role_permissions_boundary_arn = "arn:aws:iam::12345678901:policy/CostnativeBoundary"
  }

  expect_failures = [var.role_permissions_boundary_arn]
}

run "a_path_without_its_leading_slash_is_refused" {
  command = plan

  variables {
    role_path = "costnative/"
  }

  expect_failures = [var.role_path]
}

run "a_path_without_its_trailing_slash_is_refused" {
  command = plan

  variables {
    role_path = "/costnative"
  }

  expect_failures = [var.role_path]
}

run "a_path_holding_a_space_is_refused" {
  command = plan

  variables {
    role_path = "/cost native/"
  }

  expect_failures = [var.role_path]
}

run "a_path_over_512_characters_is_refused" {
  command = plan

  variables {
    role_path = "/${join("", [for i in range(511) : "a"])}/"
  }

  expect_failures = [var.role_path]
}
