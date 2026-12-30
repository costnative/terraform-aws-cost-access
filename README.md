# terraform-aws-cost-access

Grants [Costnative](https://costnative.com) read-only access to an AWS account's cost data.

Guide: <https://docs.costnative.com/connect/aws#connect-with-terraform>.

The module creates an IAM role that Costnative's connector role assumes, proving intent with the
external ID Costnative issues to your organization. In a management (or standalone) account it
also creates a private S3 bucket, a daily (or hourly) FOCUS 1.2 Data Export into it, a monthly carbon
emissions Data Export and a daily Amazon Bedrock caller Data Export beside it, which is what
Costnative reads; or it delivers the exports to a
bucket you already have, or reads a FOCUS 1.2 export that bucket already receives
([A bucket you already have](#a-bucket-you-already-have)). In a member account whose management
account you do not connect, it creates only the role, and Costnative reads the account's cost from
Cost Explorer. A member of a management account you do connect is covered by that connection: it
needs no module, and Costnative refuses a second connection for it.

The same resources are available without Terraform as a CloudFormation template,
[`cloudformation/costnative-aws-v2.json`](cloudformation/costnative-aws-v2.json), which the Costnative
console opens for you.

## Requirements

- Terraform >= 1.9 or OpenTofu >= 1.12, and the AWS provider >= 6.40.0, < 7.0.0.
- The `aws` provider configured for `us-east-1`: AWS Data Exports runs only there. The bucket can
  be elsewhere through `bucket_region`.
- Permission to create IAM roles and, in a management account, S3 buckets and Data Exports. The
  carbon emissions export also needs `sustainability:GetCarbonFootprintSummary`; without it, set
  `create_carbon_export = false` (in the template, `CreateCarbonExport` to `false`) to skip that
  export.

## Install

Terraform downloads the module and its providers from the Terraform Registry. Put the configuration of
**Quick start** in a directory of its own, with your values, and run:

```bash
terraform init
terraform apply
```

## Quick start

The Costnative provider's `costnative_provider_trust_identity` data source reads your organization's
external ID and the principal to trust; `costnative_connection` then registers the connection. This
module does not embed the Costnative provider, so no Costnative token enters your AWS pipeline
unless you put one there.

```hcl
terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
    costnative = {
      source  = "costnative/costnative"
      version = "~> 0.1.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

provider "costnative" {}

data "costnative_provider_trust_identity" "this" {
  provider_key = "aws"
}

module "costnative_aws" {
  source  = "costnative/cost-access/aws"
  version = "~> 0.1.0"

  trusted_principal_arn = data.costnative_provider_trust_identity.this.principal_arn
  external_id           = data.costnative_provider_trust_identity.this.external_id

  # Optional: keep the delivered files in the EU. The export itself always runs in us-east-1.
  # bucket_region = "eu-central-1"
}

resource "costnative_connection" "aws" {
  provider_key = "aws"
  name         = "AWS"
  credentials  = module.costnative_aws.credentials
  settings     = module.costnative_aws.settings
}
```

Set `COSTNATIVE_TERRAFORM_TOKEN` to an organization token with `manageConnections` and
`viewConnections` before you apply. The [Costnative provider's page](https://registry.terraform.io/providers/costnative/costnative/latest/docs)
lists its other settings.

`costnative_connection` retries for up to three minutes while the new role propagates through IAM.

Without the Costnative provider, leave out its blocks and give the module the two values yourself. In
Costnative, open **Settings**, **Integrations**, **AWS**, **Connect**, **Other ways to connect**,
**Terraform**. Copy the principal into `trusted_principal_arn` and the external ID into `external_id`,
add this output and read it after the apply:

```hcl
output "connection_json" {
  value = module.costnative_aws.connection_json
}
```

```bash
terraform output -raw connection_json
```

In Costnative, open **AWS IAM Console** beside **Terraform** and enter the `role_arn` as the **IAM role
ARN**. When the module created the exports, turn on **I created a FOCUS 1.2 Data Export myself** and
enter the bucket, its region and the export names from `settings`.

In a member account whose management account you do not connect, set `create_cost_export = false`.

## A second connection of the same account

A role's and a Data Export's name are unique in an AWS account, and every name the module creates
starts with `name`. To connect one account to a second Costnative organization, such as an agency's
and its client's, give the second module another `name` and read the external ID with a token of that
organization, because each organization has its own:

```hcl
variable "agency_costnative_token" {
  description = "Token of the second Costnative organization."
  type        = string
  sensitive   = true
}

provider "costnative" {
  alias     = "agency"
  api_token = var.agency_costnative_token
}

data "costnative_provider_trust_identity" "agency" {
  provider = costnative.agency

  provider_key = "aws"
}

module "costnative_aws_agency" {
  source  = "costnative/cost-access/aws"
  version = "~> 0.1.0"

  name                  = "costnative-agency"
  trusted_principal_arn = data.costnative_provider_trust_identity.agency.principal_arn
  external_id           = data.costnative_provider_trust_identity.agency.external_id
}

resource "costnative_connection" "aws_agency" {
  provider = costnative.agency

  provider_key = "aws"
  name         = "AWS"
  credentials  = module.costnative_aws_agency.credentials
  settings     = module.costnative_aws_agency.settings
}
```

AWS lets an account hold two FOCUS 1.2 and two carbon emissions Data Exports. A third connection
reads an export the account already delivers, with `bucket_exists` and `export_exists`, and sets
`create_carbon_export = false`.

## Inputs

| Name | Description | Type | Default |
|------|-------------|------|---------|
| `trusted_principal_arn` | The Costnative role your role trusts. | `string` | required |
| `external_id` | Your Costnative organization's external ID (`cf-` and 32 hex characters). | `string` | required |
| `name` | Name of the IAM role, and the start of every bucket and export name the module creates: 1 to 43 lower case letters, digits and hyphens. | `string` | `"costnative"` |
| `create_cost_export` | `true` delivers cost through Data Exports; `false` in a member account whose management account you do not connect. | `bool` | `true` |
| `create_carbon_export` | `true` creates the carbon emissions Data Export, `<name>-carbon`. | `bool` | `true` |
| `create_bedrock_caller_export` | `true` creates the Amazon Bedrock caller Data Export, `<name>-bedrock-callers`. | `bool` | `true` |
| `create_container_split_export` | `true` creates the container split Data Export, `<name>-containers`, from which Costnative shows Amazon EKS and Amazon ECS cost by cluster, namespace or service. | `bool` | `false` |
| `grant_cloudwatch_metrics` | `true` grants `cloudwatch:GetMetricData`, which reads every CloudWatch metric in the account; Costnative calls it only for the metrics a member binds to a business metric. | `bool` | `false` |
| `bucket_name` | Bucket to create for the exports, or the one you already have. Null names it `<name>-export-<account ID>`. | `string` | `null` |
| `bucket_exists` | `true` delivers to `bucket_name`, a bucket you already have, instead of creating it. | `bool` | `false` |
| `bucket_region` | Region of the export bucket; an EU region keeps the files in the EU. | `string` | `"us-east-1"` |
| `bucket_force_destroy` | `true` lets `terraform destroy` delete the bucket the module created with the files in it. Left `false`, destroy stops at a bucket that holds files. | `bool` | `false` |
| `export_prefix` | Prefix the exports are delivered under, and the only one the role reads objects in. | `string` | `"costnative"` |
| `export_exists` | `true` reads a FOCUS 1.2 export the bucket already receives instead of creating one; needs `bucket_exists` and `export_name`. | `bool` | `false` |
| `export_name` | Name of the FOCUS 1.2 Data Export, or of the one you already have. Null names it `<name>-focus`. | `string` | `null` |
| `time_granularity` | `DAILY` or `HOURLY`: how finely the FOCUS export the module creates prices each line. Hourly holds up to 24 times the rows. | `string` | `"DAILY"` |
| `role_path` | Path of the IAM role, for guardrails that require one; the role ARN carries it. | `string` | `"/"` |
| `role_permissions_boundary_arn` | IAM managed policy set as the role's permissions boundary; it must allow the role's reads. Null sets none. | `string` | `null` |
| `tags` | Tags applied to every resource. | `map(string)` | `{}` |

## Outputs

| Name | Description |
|------|-------------|
| `credentials` | `role_arn`, for `costnative_connection`. |
| `settings` | `export_bucket`, `export_bucket_region`, `export_prefix`, `export_name` and, when those exports exist, `carbon_export_name`, `bedrock_export_name` and `container_split_export_name`; empty when `create_cost_export` is false. |
| `connection_json` | The connection's credentials and settings as JSON, to paste into Costnative or to read the values from. |
| `role_arn` | ARN of the role Costnative assumes. |
| `account_id` | Account the role was created in, to confirm you targeted the right one. |

None of these authenticates. Access is the role's trust in Costnative's principal together with
your organization's external ID, and Costnative adds the external ID itself.

## Permissions granted

| Action | Resource | Why |
|---|---|---|
| `ce:GetCostAndUsage` | `*` | History before the export's first delivery, accounts with no export, and the monthly control total. |
| `ce:GetReservationUtilization` | `*` | The Reserved Instances the account holds, with their utilisation and end dates, read daily into **Commitments**. |
| `ce:GetSavingsPlansUtilizationDetails` | `*` | The Savings Plans the account holds, with their utilisation and end dates, read daily into **Commitments**. |
| `ce:GetSavingsPlansPurchaseRecommendation` | `*` | The Database Savings Plan Cost Explorer recommends buying, read daily into **Savings**. AWS charges 0.01 USD for each request: one a day, and at most five when AWS pages the answer. |
| `organizations:ListAccounts` | `*` | Which member accounts a management account's cost covers. |
| `cost-optimization-hub:ListRecommendations` | `*` | The rightsizing, idle, upgrade and commitment purchase recommendations Cost Optimization Hub computes, read daily into **Savings**. |
| `cost-optimization-hub:ListEnrollmentStatuses` | `*` | Whether the account is enrolled in Cost Optimization Hub, so a hub that is not turned on shows as the step that turns it on rather than as a refused permission. |
| `billing:GetCredits` | `*` | The credits AWS has granted the account, or in a management account its organization, with their remaining amounts and expiry, read daily into the connection's **Credits** card. |
| `cloudwatch:GetMetricData` | `*` | Daily aggregates of the CloudWatch metrics a member binds to a business metric, one call a day per binding; only when `grant_cloudwatch_metrics` is true. |
| `s3:ListBucket` | the export bucket | Finds the export's delivery for each month. |
| `s3:GetObject` | the export bucket's objects under `export_prefix` (`costnative/` by default) | Reads that delivery. |

Cost Explorer, Organizations, Cost Optimization Hub and `billing:GetCredits` have no resource-level
permissions, so `*` is the only resource those APIs accept; it grants no access to any resource in
the account. `billing:GetCredits` only reads the credits: the role cannot redeem one
(`billing:RedeemCredits`) or change anything in billing. The S3 grant exists only
when `create_cost_export` is true. The role reads object contents only under the export's
prefix, `export_prefix`; it lists the whole bucket, which shows key names but not contents, because
S3 tells a role that may list the bucket that a month not yet delivered is missing (404) rather than
forbidden (403), and Costnative reads Cost Explorer for that month instead. On a bucket you share
with other tools, the role therefore sees their key names, never their files. `cloudwatch:GetMetricData`
is granted only when `grant_cloudwatch_metrics` is true; classic CloudWatch metrics have no resource-level
permissions, so `*` is the only resource it accepts, and it reads every metric in the account, which
is why it is off by default. Costnative calls it only for the metrics a member binds to a business
metric, and a role without it keeps every other read. The role is assumable only by the principal in
`trusted_principal_arn`, and only with your organization's external ID.

## The exports

- **Table:** `FOCUS_1_2_AWS`, every column, daily granularity (hourly with
  `time_granularity = "HOURLY"`, up to 24 times the rows), CSV with GZIP, overwritten per billing
  period, under `export_prefix` (`costnative` by default), the only prefix the role may read
  objects in.
- **Carbon:** `CARBON_EMISSIONS`, every column, Parquet, in the same bucket and prefix, so the role
  needs no further permission. AWS publishes each month's provider-reported estimates by the 21st
  of the next month and delivers history back to January 2022 on the first delivery.
  `create_carbon_export = false` leaves it out.
- **Bedrock callers:** `COST_AND_USAGE_REPORT` (CUR 2.0) with caller identity (IAM principal) and
  resource IDs, daily, CSV with GZIP, only the rows of Amazon Bedrock's model offers and only the
  columns that split them by caller, in the same bucket and prefix, so the role needs no further
  permission. Costnative splits the FOCUS export's Bedrock cost by the IAM role or user that made
  the calls; the FOCUS export stays the source of every amount. AWS fills the caller from
  2026-04-08. Costnative learns the export's name from the `settings` output;
  `create_bedrock_caller_export = false` leaves it out.
- **Container split:** with `create_container_split_export = true` (in the template,
  `CreateContainerSplitExport`), `COST_AND_USAGE_REPORT` (CUR 2.0) with split cost allocation data
  and resource IDs, daily, CSV with GZIP, only the rows of Amazon EKS pods and Amazon ECS tasks on EC2
  and Fargate and only the columns that place them, in the same bucket and prefix, so the role needs
  no further permission. Costnative shows each cluster's instance cost by namespace or ECS service with
  the unused part as idle capacity, beside the EC2 rows it divides and never added to them. It
  delivers rows only once split cost allocation data is turned on for Amazon EKS or Amazon ECS in the
  management account's Cost Management preferences, from that month on; for ECS, services and tasks
  also need `enableECSManagedTags` and the `aws:ecs:serviceName` cost allocation tag activated.
  Costnative learns the export's name from the `settings` output.
- **Bucket:** when the module creates it, private, public access blocked, SSE-S3, TLS required,
  and no expiry, so a later backfill still finds past months. Only AWS Data Exports may write to it.
- **Timing:** AWS delivers the first export within 24 to 72 hours. Until then, and for months before
  the export existed, Costnative reads Cost Explorer. AWS can backfill up to 14 months of history
  into the export through a Billing support case.
- **Cost:** reading the export from Costnative is S3 data transfer out on your bill; a daily export
  is typically megabytes a month.

## A bucket you already have

Set `bucket_exists = true` with `bucket_name` and `bucket_region` naming a bucket in the account the module runs in (see
[`examples/existing-bucket`](examples/existing-bucket)). The module then creates the role, its read
grant and the exports, and no bucket: it changes nothing on the bucket, its policy included, because
a bucket policy is one document and writing it would replace every statement already there.

- **A new export there** needs the bucket's policy to let AWS Data Exports deliver. A bucket that
  already receives a Data Export from this account has it; otherwise merge this statement into the
  bucket's policy before applying, with your bucket and account id:

  ```json
  {
    "Sid": "AllowDataExportsDelivery",
    "Effect": "Allow",
    "Principal": { "Service": ["billingreports.amazonaws.com", "bcm-data-exports.amazonaws.com"] },
    "Action": ["s3:PutObject", "s3:GetBucketPolicy"],
    "Resource": ["arn:aws:s3:::<bucket>", "arn:aws:s3:::<bucket>/*"],
    "Condition": {
      "StringEquals": { "aws:SourceAccount": "<account id>" },
      "StringLike": {
        "aws:SourceArn": [
          "arn:aws:cur:us-east-1:<account id>:definition/*",
          "arn:aws:bcm-data-exports:us-east-1:<account id>:export/*"
        ]
      }
    }
  }
  ```

- **An export already there** is read instead with `export_exists = true` and its name in
  `export_name`. Costnative reads `s3://<bucket>/<export_prefix>/<export_name>/`, so it must be a
  FOCUS 1.2 export with AWS columns (`FOCUS_1_2_AWS`), every column, daily or hourly, CSV with GZIP,
  delivered under that path. The carbon emissions and Bedrock caller exports are still created
  beside it unless `create_carbon_export = false` and `create_bedrock_caller_export = false`.
- **The bucket** must not be encrypted with a customer-managed KMS key: the role has no
  `kms:Decrypt`. A wrong region or a bucket policy that denies the role shows in Costnative's Test
  connection, naming the bucket and region it could not read.

## Organization guardrails

Where a service control policy requires every new role to carry a permissions boundary or sit under
a path, set `role_permissions_boundary_arn` to the boundary policy and `role_path` to the path, such
as `/costnative/`. A boundary only narrows the role: it must allow every action under
[Permissions granted](#permissions-granted), or Costnative's reads are denied while the apply
succeeds. A path becomes part of the role ARN, `arn:aws:iam::<account>:role/costnative/<name>`,
which the `credentials` output already carries and Costnative accepts as it is.

## Security

- Nothing here is a long-lived key. Every session Costnative assumes is temporary.
- `terraform destroy` removes the role and revokes Costnative's access. It also deletes the exports and
  the bucket the module created, but stops with an error at a bucket that holds files. To delete the
  files too, apply once with `bucket_force_destroy = true`, then destroy. To keep the bucket and your
  history, take it out of the state first:
  `terraform state rm 'module.costnative_aws.aws_s3_bucket.export[0]'`.

## Versions

Versions are `v0.1.N`, and each release raises the last number. Where a release asks you to change something,
that line of its [release notes](https://github.com/costnative/terraform-aws-cost-access/releases) starts with `Breaking:`.

## Support

Questions, bugs, ideas and vulnerabilities all go to <https://costnative.com/contact>. Name the version you
use and the message you saw, and leave out tokens. [SECURITY.md](https://github.com/costnative/terraform-aws-cost-access/blob/main/SECURITY.md)
says what else a vulnerability report needs.

## Documentation for AI agents

The documentation is Markdown too. The guide to this package is
<https://docs.costnative.com/connect/aws.md>, and <https://docs.costnative.com/llms.txt> is where an
agent starts. Every guide is Markdown at its address with `.md` at the end, and
<https://docs.costnative.com/llms-full.txt> holds them all in one file to search.

## License

Apache-2.0, see [LICENSE](LICENSE).
