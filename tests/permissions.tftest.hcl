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
  bucket_name           = "acme-export"
}

run "the_role_carries_only_its_inline_policies" {
  command = apply

  assert {
    condition = sort(flatten([
      for policy in concat([aws_iam_role_policy.costnative_cost_read], aws_iam_role_policy.costnative_export_read, aws_iam_role_policy.costnative_cloudwatch_read) : [
        for statement in jsondecode(policy.policy).Statement : statement.Sid
      ]
      ])) == sort([
      "CostExplorerReadOnly",
      "CostExplorerCommitmentsReadOnly",
      "OrganizationsReadOnly",
      "CostOptimizationHubReadOnly",
      "CreditsReadOnly",
      "ExportBucketList",
      "ExportObjectRead",
    ])
    error_message = "The role's inline policies must hold exactly these statements: a new one widens every customer's grant, so it is named here deliberately, beside the backend call that needs it."
  }

  assert {
    condition = sort(one([
      for statement in jsondecode(aws_iam_role_policy.costnative_cost_read.policy).Statement : statement.Action
      if statement.Sid == "CostExplorerCommitmentsReadOnly"
      ])) == sort([
      "ce:GetReservationUtilization",
      "ce:GetSavingsPlansUtilizationDetails",
      "ce:GetSavingsPlansPurchaseRecommendation",
    ])
    error_message = "The commitment statement reads the commitments held and the Database Savings Plan Cost Explorer recommends, and nothing that writes."
  }

  assert {
    condition     = length(aws_iam_role.costnative.managed_policy_arns) == 0
    error_message = "The role must carry no managed policy: every action it holds is granted by its inline policies, which Costnative's build checks against what the backend calls."
  }
}

run "grant_cloudwatch_metrics_adds_only_the_metrics_read" {
  command = apply

  variables {
    grant_cloudwatch_metrics = true
  }

  assert {
    condition = sort(flatten([
      for policy in concat([aws_iam_role_policy.costnative_cost_read], aws_iam_role_policy.costnative_export_read, aws_iam_role_policy.costnative_cloudwatch_read) : [
        for statement in jsondecode(policy.policy).Statement : statement.Sid
      ]
      ])) == sort([
      "CostExplorerReadOnly",
      "CostExplorerCommitmentsReadOnly",
      "OrganizationsReadOnly",
      "CostOptimizationHubReadOnly",
      "CreditsReadOnly",
      "ExportBucketList",
      "ExportObjectRead",
      "CloudWatchMetricsReadOnly",
    ])
    error_message = "grant_cloudwatch_metrics must add the CloudWatchMetricsReadOnly statement and nothing else."
  }

  assert {
    condition = flatten([
      for statement in jsondecode(aws_iam_role_policy.costnative_cloudwatch_read[0].policy).Statement : statement.Action
    ]) == ["cloudwatch:GetMetricData"]
    error_message = "The opt-in statement must grant cloudwatch:GetMetricData alone: Costnative never lists metrics or reads statistics another way."
  }
}
