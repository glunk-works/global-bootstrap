# Checks for the bounty-infra workload policy's statement set and its no-KMS rule (#124).
# Run with `tofu -chdir=infra init -backend=false && tofu -chdir=infra test`; no AWS
# credentials are needed: the provider is mocked and every run only plans.

mock_provider "aws" {
  # Without a well-formed ARN the mock gives each policy a random one at plan time, and the
  # provider rejects every policy attachment's policy_arn.
  mock_resource "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::123456789012:policy/placeholder"
    }
  }
}

# Obvious dummies for every required root variable, as in oidc_subjects.tftest.hcl, so this
# file does not depend on what infra/terraform.tfvars holds.
variables {
  bootstrap_bucket_name          = "placeholder-bootstrap-bucket"
  findings_bucket_name           = "placeholder-findings-bucket"
  github_organization            = "placeholder-org"
  bedrock_rag_source_bucket_name = "placeholder-rag-source-bucket"
  bounty_infra_vultr_api_key     = "placeholder-not-a-real-key"
  bounty_infra_operator_ssh_key  = "placeholder-not-a-real-key"
}

run "bounty_infra_policy_is_the_two_statements" {
  command = plan

  assert {
    condition     = length(jsondecode(aws_iam_policy.bounty_infra_policy.policy).Statement) == 2
    error_message = "the bounty-infra policy must have exactly two statements"
  }

  assert {
    condition = toset([for s in jsondecode(aws_iam_policy.bounty_infra_policy.policy).Statement : s.Sid]) == toset([
      "AllowChainingIntoScannerWriter", "ReadOwnParameters"
    ])
    error_message = "the bounty-infra policy's Sids must be exactly AllowChainingIntoScannerWriter and ReadOwnParameters"
  }

  assert {
    condition = [
      for s in jsondecode(aws_iam_policy.bounty_infra_policy.policy).Statement :
      toset(flatten([s.Action])) == toset(["sts:AssumeRole"]) if s.Sid == "AllowChainingIntoScannerWriter"
    ] == [true]
    error_message = "AllowChainingIntoScannerWriter must grant exactly sts:AssumeRole, once"
  }

  assert {
    condition = [
      for s in jsondecode(aws_iam_policy.bounty_infra_policy.policy).Statement :
      toset(flatten([s.Action])) == toset(["ssm:GetParameter", "ssm:GetParameters"]) if s.Sid == "ReadOwnParameters"
    ] == [true]
    error_message = "ReadOwnParameters must grant exactly ssm:GetParameter and ssm:GetParameters, once"
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_policy.bounty_infra_policy.policy).Statement :
      alltrue([for a in flatten([s.Action]) : !startswith(lower(a), "kms:")]) if s.Effect == "Allow"
    ])
    error_message = "no Allow statement may grant a kms: action"
  }
}
