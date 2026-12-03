# Checks for the bootstrap PR-time plan role (#30). Run with
# `tofu -chdir=infra init -backend=false && tofu -chdir=infra test`; no AWS credentials are
# needed: the provider is mocked and every run only plans.

mock_provider "aws" {
  # Without a well-formed ARN the mock gives each policy a random one at plan time, and the
  # provider rejects every policy attachment's policy_arn.
  mock_resource "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::123456789012:policy/placeholder"
    }
  }

  mock_resource "aws_dynamodb_table" {
    defaults = {
      arn = "arn:aws:dynamodb:us-east-1:123456789012:table/global-tofu-lock"
    }
  }
}

# Obvious dummies for every required root variable, as in oidc_subjects.tftest.hcl.
variables {
  bootstrap_bucket_name          = "placeholder-bootstrap-bucket"
  github_organization            = "placeholder-org"
  bedrock_rag_source_bucket_name = "placeholder-rag-source-bucket"
  bounty_infra_vultr_api_key     = "placeholder-not-a-real-key"
  bounty_infra_operator_ssh_key  = "placeholder-not-a-real-key"
}

run "trust_policy_is_one_literal_subject" {
  command = plan

  assert {
    condition     = length(jsondecode(aws_iam_role.bootstrap_plan_role.assume_role_policy).Statement) == 1
    error_message = "the trust policy must have exactly one statement"
  }

  assert {
    condition     = toset(keys(jsondecode(aws_iam_role.bootstrap_plan_role.assume_role_policy).Statement[0].Condition)) == toset(["StringEquals"])
    error_message = "the trust condition must be StringEquals only"
  }

  assert {
    condition     = jsondecode(aws_iam_role.bootstrap_plan_role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:glunk-works@295891085/global-bootstrap@1277277084:environment:pr-plan"
    error_message = "the sub must be the one immutable pr-plan Environment subject, as a plain string"
  }

  assert {
    condition     = jsondecode(aws_iam_role.bootstrap_plan_role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com"
    error_message = "the aud must be sts.amazonaws.com"
  }
}

run "policy_is_the_minimum_set" {
  command = plan

  # The Sids are exactly the seven the spec names.
  assert {
    condition = toset([for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement : s.Sid]) == toset([
      "ReadBootstrapState", "ListBootstrapStatePrefix", "ReadPlanDataSources",
      "DescribeStateLockTable", "ListForPlanDataSources", "DenyBountyFindingsDataAccess", "DenyBountyInfraSecrets"
    ])
    error_message = "the policy must hold exactly the seven named statements"
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement :
      alltrue([for a in flatten([s.Action]) : contains([
        "s3:GetObject", "s3:ListBucket", "iam:GetOpenIDConnectProvider",
        "iam:ListOpenIDConnectProviders", "dynamodb:DescribeTable"
      ], a)]) if s.Effect == "Allow"
    ])
    error_message = "an Allow statement grants an action outside the minimum set"
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement :
      alltrue([for a in flatten([s.Action]) : !startswith(a, "kms:")]) if s.Effect == "Allow"
    ])
    error_message = "no Allow statement may grant a kms: action"
  }

  assert {
    condition = length([
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement :
      flatten([s.Resource]) if s.Sid == "ReadBootstrapState"
    ][0]) == 1
    error_message = "ReadBootstrapState must have exactly one resource"
  }

  assert {
    condition = endswith([
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement :
      flatten([s.Resource])[0] if s.Sid == "ReadBootstrapState"
    ][0], "/bootstrap/global-bootstrap.tfstate")
    error_message = "ReadBootstrapState must name the bootstrap state object"
  }

  assert {
    condition = [
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement : s.Sid if contains(keys(s), "Condition")
    ] == ["ListBootstrapStatePrefix"]
    error_message = "only ListBootstrapStatePrefix may carry a Condition"
  }

  assert {
    condition = toset([
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement : keys(s.Condition) if s.Sid == "ListBootstrapStatePrefix"
    ][0]) == toset(["StringLike"])
    error_message = "the list condition must be StringLike only"
  }

  assert {
    condition = toset(flatten([
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement : s.Condition.StringLike["s3:prefix"] if s.Sid == "ListBootstrapStatePrefix"
    ])) == toset(["bootstrap/*", "env:/*"])
    error_message = "the list prefixes must be exactly bootstrap/* and env:/*"
  }

  assert {
    condition = [
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement : s.Sid if contains(flatten([s.Resource]), "*")
    ] == ["ListForPlanDataSources"]
    error_message = "\"*\" may be a resource only in ListForPlanDataSources"
  }

  assert {
    condition = [
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement :
      s.Effect == "Allow" && toset(flatten([s.Action])) == toset(["dynamodb:DescribeTable"]) && length(flatten([s.Resource])) == 1 && flatten([s.Resource])[0] == "arn:aws:dynamodb:us-east-1:123456789012:table/global-tofu-lock"
      if s.Sid == "DescribeStateLockTable"
    ] == [true]
    error_message = "DescribeStateLockTable must allow only dynamodb:DescribeTable on the one lock table ARN"
  }

  assert {
    condition = [
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement :
      s.Effect == "Deny" && toset(flatten([s.Action])) == toset(["s3:*", "kms:*"]) && length(flatten([s.Resource])) == 3
      if s.Sid == "DenyBountyFindingsDataAccess"
    ] == [true]
    error_message = "the findings Deny must deny s3:* and kms:* on exactly three resources"
  }

  assert {
    condition = [
      for s in jsondecode(aws_iam_role_policy.bootstrap_plan_policy.policy).Statement :
      s.Effect == "Deny" && toset(flatten([s.Action])) == toset(["ssm:GetParameter*"]) && length(flatten([s.Resource])) == 1 && endswith(flatten([s.Resource])[0], ":parameter/bounty-infra/*")
      if s.Sid == "DenyBountyInfraSecrets"
    ] == [true]
    error_message = "the bounty-infra Deny must deny ssm:GetParameter* on /bounty-infra/*"
  }
}

# The subject is a literal, not computed from the org variable.
run "subject_ignores_github_organization" {
  command = plan

  variables {
    github_organization = "another-placeholder-org"
  }

  assert {
    condition     = jsondecode(aws_iam_role.bootstrap_plan_role.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == "repo:glunk-works@295891085/global-bootstrap@1277277084:environment:pr-plan"
    error_message = "the sub must not change with github_organization"
  }
}
