# Decision log

DRAFT, 2026-10-02: reconstructed from commit messages, with PR numbers as the source. IDs are
assigned in the order the PRs merged. Review before merge. New entries append; never renumber.

## GB-D1: PR-time plan runs on a separate read-only role (#1)

Widening the apply role's subject to accept `pull_request` would hand apply-capable credentials
to any PR, because workflow edits in a PR take effect for its own run. Each opted-in project
gets a second, read-only role assumable only from `:pull_request`, with an explicit Deny on the
findings bucket.

## GB-D2: Environment subjects are added to the apply role, not substituted (#1)

A job under a GitHub Environment presents `...:environment:<name>`. `extra_oidc_subjects` appends
it to the branch subject, since sibling workflows on the same role still present the branch
subject. Narrowing to the environment subject alone is a possible follow-up.

## GB-D3: Scanner VM credential is a chained, narrower role (#3)

bounty-scanner-s3-writer is reached by `sts:AssumeRole` from the existing bounty-infra identity,
not by a new OIDC subject. It has an explicit Deny on `PutObject` to `roe/*`.

## GB-D4: Remove the dormant bedrock-serverless-rag role until its identity sprint (#5)

The old grant had `iam:CreateRole` and `iam:PassRole` on `*` and became assumable the moment the
repo transferred into the org. It returned in #11 with a permissions boundary, an IAM role-path
scope and a findings Deny covering `kms:` as well as `s3:`.

## GB-D5: Per-project OIDC subject prefix (BR-D27) (#8)

`oidc_subject_prefix` overrides the computed `repo:<org>/<repo>` for ID-qualified subjects. The
default leaves every existing rendered subject byte-identical.

## GB-D6: Trust-policy subject uses StringEquals, never StringLike (F2) (#9)

In IAM StringLike, `*` matches `:`, so a wildcard in `extra_oidc_subjects` would glob past the
federated principal. Every rendered subject is exact.

## GB-D7: State encryption is client-side, key lives beside the bucket (BR-D22) (#11)

The mechanism is OpenTofu's native `encryption {}` block, not SSE-KMS, because SSE does not
protect state from a role that can `GetObject` it, and a plan role is assumable from any PR.
Flipping the bucket to SSE-KMS would also break every sibling plan. The key is created in this
repo so it outlives any project's destroy cycles. The plan role holds `Decrypt` and
`DescribeKey` only, not `GenerateDataKey`.

## GB-D8: bounty-infra's secrets live in SSM Parameter Store, read only by its apply role (#66)

bounty-infra's two secret values are `SecureString` parameters under `/bounty-infra/`, declared
here with write-only values (`value_wo`), so no value is ever in state. They use the AWS-managed
`aws/ssm` key, not a customer-managed one: `Decrypt` comes from that key's own key policy, which
allows any principal in the account to decrypt only through SSM, so no IAM KMS grant is needed
and the apply role's `ssm:GetParameter`/`ssm:GetParameters` grant on `/bounty-infra/*` is what
limits who can read; no other CI role in the account can read that path, so a dedicated key
would add cost without narrowing who can decrypt. Nothing in `infra/` looks the key up, because
AWS creates it on first use (#68). The plan role gets no `ssm:GetParameter*` grant on the path.
The apply role also trusts `environment:scan`, a required-reviewer
Environment limited to `main`, for run-scan.yml's execute-scan job. Non-secret configuration (role
ARNs, bucket and table names) and the operator IP, which changes with the operator's address,
stay in that repo's GitHub Environment secrets.

## GB-D9: The apply role's branch subject is optional per project (#72)

`apply_trusts_main` (default `true`) controls whether a project's apply role trusts
`:ref:refs/heads/main`. This is GB-D2's follow-up: a project whose apply-role jobs all run under
Environments drops the branch subject, so the role is reachable only through those Environments'
approvals. A validation refuses an apply role left with no subject. bounty-infra sets `false`:
its apply job runs under `production` and its scan job under `scan`; no other workflow there
assumes the role.

## GB-D10: global-bootstrap's own PR plan runs on a dedicated read-only role behind pr-plan (#30)

The PR plan for `infra/` runs on `github-actions-global-bootstrap-plan`, a dedicated role in
`infra/bootstrap_plan_role.tf`, not a `var.projects` entry, which would also create an apply
role. It trusts only the immutable `environment:pr-plan` subject, written as a literal, with
`StringEquals`. The plan is `-refresh=false`, so the role needs no read of the findings bucket
or the `/bounty-infra/` parameters, and GB-D8 holds; both are denied outright. The trade-off is
a drift-blind PR plan: the plan `scripts/apply.ps1` makes stays authoritative. The maintainer's
approval of a run is approval to execute the PR's workflow and `infra/` code with the role's
read credentials, so it follows a read of the whole PR diff.

## GB-D11: The ECS service-linked role is forgotten from state, not deleted (#43)

After the Fargate-era grants were retired (BI-D5) and tri-loop's ECS grant was removed (PR #41), no
workload policy in this root grants ECS. A `removed` block with `destroy = false` drops the role
from state and leaves it in the account, because AWS refuses deletion while the role is in use and
usage cannot be seen from the repo. Deleting it is a manual maintainer step, taken only after the
account shows nothing uses it. If ECS is needed again, AWS creates the role on demand, or an
`import` block can bring it back under management.

2026-12-03: The maintainer confirmed the role was unused and deleted it from the account, and the
role was confirmed absent that day (`aws iam get-role` for `AWSServiceRoleForECS` returned
`NoSuchEntity`). This change also deletes the `removed` block from `infra/main.tf`, since the role
it protected is gone.

## GB-D12: A project's plan role drops the pull_request subject once its PR plan runs behind a required-reviewer Environment (#56)

`plan_trusts_pull_request` (default `true`) controls whether a project's read-only plan role
trusts the `:pull_request` subject. A project sets it to `false` once its PR-time plan job runs
behind a required-reviewer GitHub Environment and that Environment's subject is listed in
`extra_plan_oidc_subjects`. The reason: a pull_request run uses the PR's own copy of the
workflow, so a plan role that still trusts `:pull_request` could be assumed by a PR with no
reviewer approval, which bypasses the Environment gate. A validation in `infra/variables.tf`
refuses a plan role that has opted out and lists no extra plan subject, so the opt-out can never
leave a role that nothing can assume. bounty-infra, whose `:pull_request` subject #34 dropped,
trusts only `environment:infra-plan`. bedrock-serverless-rag, whose `:pull_request` subject #54
dropped, trusts `ref:refs/heads/main` (its push-triggered plan) and `environment:pr-plan`. This
supersedes GB-D1's "assumable only from `:pull_request`" wording for a project that opts out; the
rest of GB-D1 (a separate read-only role, and the explicit Deny on the findings bucket) stands.

This repo does not enforce the Environment. The count validation checks only that an opted-out
plan role lists at least one extra plan subject, and the shape check on `extra_plan_oidc_subjects`
entries checks only that each entry is an `environment:` or `ref:refs/` subject. Nothing here
checks that the named Environment exists or carries a required-reviewer rule; that rule lives in
the consuming repo's GitHub settings and is a maintainer obligation. A missing or deleted
Environment is recreated with no protection rules by the next run that names it, so its reviewer
rule must exist whenever the plan role does. Approving a PR's run executes that PR's own workflow
and code with the plan role's read credentials, so the approval follows a read of the whole PR
diff, the same trade-off GB-D10 records for this repo's own plan role.

## GB-D13: Shared state locking moves off DynamoDB in three phases (#7)

The maintainer decided to adopt the S3 state lock file (`use_lockfile`) for the shared state
backend, in place of the `global-tofu-lock` DynamoDB table, in phases. (This lock file is
unrelated to the provider dependency lock file `infra/.terraform.lock.hcl`, and to
`-lockfile=readonly`, which this repo already calls "lock file".) Phase one: each consumer
backend holds both locks at once, `use_lockfile` and `dynamodb_table`. Phase two: consumers drop
`dynamodb_table`. Phase three: this repo removes the `state_locks` table and whatever exists only
for it. This entry records the decision only and changes no infrastructure; each phase is a
later task.

The first reason is cost. The `PAY_PER_REQUEST` table goes away. Lock operations become requests
on the existing state bucket, so locking still costs something, but nothing is provisioned for
it. The second reason is per-project scope. Lock state moves under each project's own state
prefix, so locking gets the same per-project scope as the state grant (the
`AllowReadWriteToSpecificPrefix` statement of `pipeline_state_policy` in `infra/main.tf`), and
phase three removes the table-wide `AllowDynamoDBStateLocking` grant. The timing reason: the
table has few consumers now, so the migration is cheaper now than after another consumer joins.
bedrock-serverless-rag's plan to move onto the table as it exists today proceeds independently.

The OpenTofu facts below are attributed to OpenTofu's documentation as read on 2026-12-03, the
date of this entry, and are not stated as bare fact:

- The S3 backend supports `use_lockfile` from OpenTofu 1.10, so every consumer repo has to be
  on 1.10 or later. The 1.10 documentation of the S3 backend describes `use_lockfile` and the
  1.9 documentation does not; the OpenTofu 1.10.0 release post lists native S3 state locking.
  The documentation gives no "added in" sentence for it.
- OpenTofu's S3 backend documentation says that both the S3 and the DynamoDB locking mechanisms
  are fully supported and that the OpenTofu team has no plans to deprecate either option.
- The same documentation presents `use_lockfile=true` alongside `dynamodb_table` as the first
  migration step: the lock is acquired in S3 first and then in DynamoDB, and counts as acquired
  only when both succeed. Phase one relies on this.
- The documentation says the lock file is an object in the same bucket that stores the state,
  and for workspaces that it is stored right next to its related state object.

2026-12-04: The lock file leaves versions behind. The state bucket is versioned
(`aws_s3_bucket_versioning.state_versioning` in `infra/main.tf`) and has no lifecycle
configuration, so each lock cycle under `use_lockfile` leaves one noncurrent version of the lock
file and one delete marker under the state prefix, for this repo and for each consumer in phase one
or later. This rests on the lock object being written when the lock is taken and deleted on unlock
without a version id; this note does not re-read OpenTofu's documentation for that, so treat it as
the expected behaviour, to be confirmed against a version listing. Nothing expires these entries.
The maintainer accepts the accumulation: the objects are tiny and the cost is negligible. No
lifecycle rule is added, for three reasons. AWS's S3 User Guide page on lifecycle configuration
elements, read on 2026-12-04, describes a rule's filter as selecting by key prefix, object tags and
object size, and describes no key-suffix filter, so a rule cannot be scoped to `.tflock` keys. This
repo does not know the state key each consumer chooses under its project prefix, so a prefix cannot
stand in for the suffix. A rule that expires noncurrent versions generally would also expire the
state file's own earlier versions, which the bucket's versioning exists to keep. The entries show up
in the version listing that the README's Retiring a Project section tells the maintainer to read.
