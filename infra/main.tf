provider "aws" {
  region  = var.aws_region
  profile = var.aws_profile
}

data "aws_caller_identity" "current" {}

# ---------------------------------------------------------
# 1. Global State Storage (S3 Bucket)
# ---------------------------------------------------------
resource "aws_s3_bucket" "state_bucket" {
  bucket        = var.bootstrap_bucket_name
  force_destroy = false
}

resource "aws_s3_bucket_versioning" "state_versioning" {
  bucket = aws_s3_bucket.state_bucket.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state_encryption" {
  bucket = aws_s3_bucket.state_bucket.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# ---------------------------------------------------------
# 2. Distributed State Lock (DynamoDB Table)
# ---------------------------------------------------------
resource "aws_dynamodb_table" "state_locks" {
  name         = "global-tofu-lock"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }
}

# ---------------------------------------------------------
# 2a. State bucket encryption key (BR-D22, S2-T0c)
# ---------------------------------------------------------
# BR-D22 says the key-provider choice is "upstream's to make" -- no upstream issue was ever
# filed for it, and no key existed anywhere (state_bucket above still relies on the bucket's
# own SSE-S3 default). Created HERE, beside the bucket it will eventually protect, rather than
# in any per-project root: a project's own state (and any CMK declared alongside it) is
# destroyed by that project's own destroy/apply cycles, and this key must outlive all of them.
#
# ⚠️ BR-D22 (docs/hardening_roadmap.md, bedrock-serverless-rag) is explicit that the mechanism
# is OpenTofu's NATIVE, CLIENT-SIDE `terraform { encryption { key_provider "aws_kms" ... } }`
# block -- each consuming repo (including this one, for its OWN state) owns its own
# `encryption {}` block pointed at a key. It is deliberately NOT `aws_s3_bucket_server_side_
# encryption_configuration`'s `kms_master_key_id` (server-side SSE-KMS): the roadmap's own
# reasoning is that SSE-S3/SSE-KMS does not protect a state file from anyone who can
# legitimately `s3:GetObject` it -- which includes a plan role assumable from any pull
# request -- so flipping `state_encryption` above to SSE-KMS would not deliver the control
# BR-D22 asks for, AND would break every sibling project's plan (bounty-infra holds no `kms:`
# grant anywhere) the moment it landed. This PR
# only creates the key and grants bedrock-serverless-rag's two roles `kms:Decrypt`/
# `GenerateDataKey`/`DescribeKey` on it, so the grant exists before whichever later change adds
# bedrock-serverless-rag's own `encryption {}` block (and, separately, migrates its state under
# this shared bucket's `bedrock-serverless-rag/*` prefix -- its backend still points at its own
# `personal-bedrock-lab-state` bucket today, unrelated to this one). Wiring the key in for every
# OTHER project is separate again, out of scope here.
resource "aws_kms_key" "state_key" {
  description             = "KMS key for OpenTofu state bucket encryption (BR-D22)"
  deletion_window_in_days = 30
  enable_key_rotation     = true
}

# ---------------------------------------------------------
# 3. Centralized Vulnerability Findings Storage
# ---------------------------------------------------------
# Guard: a plan that destroys or replaces this key fails at plan time while this block stays
# at this address. Every object in the findings archive is encrypted with it by default, so
# scheduling it for deletion or replacing it leaves the archive unreadable even with the bucket
# intact.
# The guard ends there: deleting the resource block (or replacing it with a `removed` block), or
# renaming the address without a `moved` block, lifts it, so any diff touching this resource's
# address needs the same review as deleting the lifecycle line below.
resource "aws_kms_key" "findings_key" {
  description             = "KMS Key for Bug Bounty Findings S3 Bucket"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  lifecycle {
    prevent_destroy = true
  }
}

# Guard: a plan that destroys or replaces this bucket fails at plan time while this block stays
# at this address. It holds the findings archive; force_destroy = false only stops a destroy at
# apply time, after the plan was approved.
# The guard ends there: deleting the resource block (or replacing it with a `removed` block), or
# renaming the address without a `moved` block, lifts it, so any diff touching this resource's
# address needs the same review as deleting the lifecycle line below.
resource "aws_s3_bucket" "findings_bucket" {
  bucket        = var.findings_bucket_name
  force_destroy = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "findings_encryption" {
  bucket = aws_s3_bucket.findings_bucket.id
  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = aws_kms_key.findings_key.arn
      sse_algorithm     = "aws:kms"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "findings_privacy" {
  bucket                  = aws_s3_bucket.findings_bucket.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ---------------------------------------------------------
# 4. Secure Identity Federation (GitHub OIDC Provider)
# ---------------------------------------------------------
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

# ---------------------------------------------------------
# 5. Dynamic CI/CD Roles (Generated 1 per project)
# ---------------------------------------------------------

# The OIDC subject prefix each project's roles are built from. Defaults to the
# plain computed form; a project can override via `oidc_subject_prefix` when it
# presents an ID-qualified subject instead (BR-D27). The default preserves
# every existing project's rendered value byte-for-byte.
locals {
  subject_prefix = {
    for k, v in var.projects :
    k => coalesce(v.oidc_subject_prefix, "repo:${var.github_organization}/${v.repo_name}")
  }
}

resource "aws_iam_role" "github_actions_role" {
  for_each = var.projects

  name = "github-actions-${each.key}"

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
          # StringEquals, not StringLike (F2): in IAM StringLike, '*' matches ':' too, so an
          # extra_oidc_subjects entry containing a wildcard would glob silently past this
          # role's federated principal. Every rendered subject is wildcard-free today, which
          # is what makes this behaviour-preserving -- it removes the mechanism rather than
          # relying on the values staying clean.
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
            # A job that references a GitHub Environment does NOT present the
            # branch subject: the environment filter takes precedence, so the
            # subject becomes `...:environment:<name>` and this role would
            # reject it. A project gating a deploy behind an Environment must
            # therefore list that subject in `extra_oidc_subjects`. The branch
            # subject stays trusted unless the project sets apply_trusts_main =
            # false, once none of its jobs on this role runs outside an
            # Environment (GB-D9).
            "token.actions.githubusercontent.com:sub" = concat(
              each.value.apply_trusts_main ? ["${local.subject_prefix[each.key]}:ref:refs/heads/main"] : [],
              [for s in each.value.extra_oidc_subjects : "${local.subject_prefix[each.key]}:${s}"]
            )
          }
        }
      }
    ]
  })
}

# No workload policy in this root grants ECS, so the ECS service-linked role is no longer managed
# here. This block makes the next apply forget the role from state without deleting it in AWS;
# deleting it from the account is a manual step for the maintainer (GB-D11 says why).
removed {
  from = aws_iam_service_linked_role.ecs

  lifecycle {
    destroy = false
  }
}

# ---------------------------------------------------------
# 6. Dynamic State Access Policy (Inline - State Scope Only)
# ---------------------------------------------------------
resource "aws_iam_role_policy" "pipeline_state_policy" {
  for_each = var.projects

  name = "${each.key}-state-policy"
  role = aws_iam_role.github_actions_role[each.key].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "AllowListBucketOfSpecificPrefix"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = aws_s3_bucket.state_bucket.arn
        Condition = {
          StringLike = { "s3:prefix" : ["${each.key}/*"] }
        }
      },
      {
        Sid      = "AllowReadWriteToSpecificPrefix"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = "${aws_s3_bucket.state_bucket.arn}/${each.key}/*"
      },
      {
        Sid      = "AllowDynamoDBStateLocking"
        Effect   = "Allow"
        Action   = ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:DeleteItem"]
        Resource = aws_dynamodb_table.state_locks.arn
      }
    ]
  })
}