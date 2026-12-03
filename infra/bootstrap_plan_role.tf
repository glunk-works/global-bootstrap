# ==============================================================================
# BOOTSTRAP PR-TIME PLAN ROLE (read-only, this repo's own plan)
# ==============================================================================
# The role the `bootstrap-plan` workflow (.github/workflows/bootstrap-plan.yml) assumes to
# run `tofu plan` for infra/ on a pull request, so the maintainer reviews the plan before
# applying by hand. Nothing here applies, and the role cannot write state or change a resource.
#
# WHY THIS IS NOT a var.projects entry: every entry also creates an apply-capable
# `github-actions-*` role and a state policy on a `<key>/*` prefix, and this repo's state
# is at bootstrap/global-bootstrap.tfstate, not under a project key. So it is a dedicated role,
# in the pattern of the bounty-infra and bedrock-serverless-rag plan roles in plan_roles.tf
# (a separate read-only role, Environment-subject trust, no `:pull_request` subject).
#
# WHY THE PLAN IS `-refresh=false`: a refresh would need s3:ListBucket on the findings
# bucket (the provider's bucket read is a HeadBucket, authorized only by s3:ListBucket, which
# also lists the findings object keys) and a decrypting ssm:GetParameter on the two
# /bounty-infra/ SecureString parameters, which GB-D8 reserves to the bounty-infra apply role.
# So the PR plan shows what the PR changes against the recorded state and is drift-blind; the
# plan scripts/apply.ps1 makes before every apply stays the authoritative one.
#
# A CHANGE TO THIS ROLE IS NOT PLANNED WITH ITSELF: the workflow assumes the role, its trust
# policy and its permission policy as currently applied in AWS, so any change to them takes
# effect only after the hand apply. A PR whose own run needs a new grant therefore fails that
# run until the apply. A trust-policy change (the bootstrap_plan_subject literal, say) is not
# tested by its own pre-apply run, because the subject the run presents comes from GitHub, not
# from this file. Once it is applied, a trust policy that no longer matches what the run
# presents makes every later run fail at the assume-role step, before init or plan, so the
# post-apply re-run is the check that the new trust still admits the run. Re-run the job after
# the apply (#125). The re-run waits for the `pr-plan` Environment approval again, and approving
# it means what APPROVAL RESIDUAL below says. A change that moves the subject to a different
# Environment needs that Environment to exist, with the maintainer as required reviewer,
# before any PR that names it is opened.
#
# The grants are the minimum for that plan: the state object, the state bucket's prefix list,
# a read-only describe of the state lock table (the provider describes
# aws_dynamodb_table.state_locks while planning even with -refresh=false), and two data
# sources (the GitHub OIDC provider and the caller identity). The role holds no
# KMS verb at all. It needs no state-encryption verb (kms:Decrypt,
# kms:GenerateDataKey), because this repo's own state is not client-side encrypted today:
# read the comment on StateEncryptionKeyReadAccess in plan_roles.tf before adding one.
#
# APPROVAL RESIDUAL: approving any run executes the PR's own code, meaning the workflow and
# everything under infra/ (providers, the lock file, data sources), with the role's read
# credentials and the BEDROCK_RAG_SOURCE_BUCKET_NAME secret, and the run's log is public, where
# masking covers only exact strings; such code can publish the bootstrap state the role reads,
# which is the whole of this module's recorded configuration, holding the BR-D4-restricted
# bucket name and the account id though no secret parameter value (the parameters are
# write-only). The maintainer therefore reads the whole PR diff before approving. Also: a
# `pr-plan` Environment missing or deleted is recreated with no protection rules by the next
# run that names it, so the reviewer rule must exist whenever the role does.
#
# TRUST: one subject, the immutable, ID-qualified Environment subject below, compared with
# StringEquals. It is a literal, not built from var.github_organization or any variable (a
# variable could be overridden with -var or TF_VAR_ at apply time). The role does not trust the
# bare pull_request subject, any ref subject, or the plain repo:glunk-works/global-bootstrap
# form: the repo's immutable-subject setting is on, so a repo later created under the same
# name presents a different subject.

locals {
  bootstrap_plan_subject = "repo:glunk-works@295891085/global-bootstrap@1277277084:environment:pr-plan"
}

resource "aws_iam_role" "bootstrap_plan_role" {
  name        = "github-actions-global-bootstrap-plan"
  description = "Read-only PR-time tofu plan role for global-bootstrap"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = data.aws_iam_openid_connect_provider.github.arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            "token.actions.githubusercontent.com:sub" = local.bootstrap_plan_subject
          }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "bootstrap_plan_policy" {
  name = "global-bootstrap-plan-read"
  role = aws_iam_role.bootstrap_plan_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadBootstrapState"
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.state_bucket.arn}/bootstrap/global-bootstrap.tfstate"
      },
      {
        # The S3 backend lists the env:/ workspace prefix during init.
        Sid      = "ListBootstrapStatePrefix"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = aws_s3_bucket.state_bucket.arn
        Condition = {
          StringLike = { "s3:prefix" : ["bootstrap/*", "env:/*"] }
        }
      },
      {
        Sid      = "ReadPlanDataSources"
        Effect   = "Allow"
        Action   = "iam:GetOpenIDConnectProvider"
        Resource = data.aws_iam_openid_connect_provider.github.arn
      },
      {
        # The provider describes the lock table while planning, even with -refresh=false.
        Sid      = "DescribeStateLockTable"
        Effect   = "Allow"
        Action   = "dynamodb:DescribeTable"
        Resource = aws_dynamodb_table.state_locks.arn
      },
      {
        # iam:ListOpenIDConnectProviders does not support a resource scope.
        Sid      = "ListForPlanDataSources"
        Effect   = "Allow"
        Action   = "iam:ListOpenIDConnectProviders"
        Resource = "*"
      },
      {
        # Same three resources as bounty_infra_plan_policy's statement of this Sid, so a
        # later Allow cannot open the findings archive to this role.
        Sid    = "DenyBountyFindingsDataAccess"
        Effect = "Deny"
        Action = ["s3:*", "kms:*"]
        Resource = [
          aws_s3_bucket.findings_bucket.arn,
          "${aws_s3_bucket.findings_bucket.arn}/*",
          aws_kms_key.findings_key.arn
        ]
      },
      {
        # GB-D8: so a later Allow cannot open the bounty-infra parameters to this role.
        Sid      = "DenyBountyInfraSecrets"
        Effect   = "Deny"
        Action   = "ssm:GetParameter*"
        Resource = "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/bounty-infra/*"
      }
    ]
  })
}
