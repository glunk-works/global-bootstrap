# Threat model

DRAFT, 2026-10-02: derived from the IAM and trust-policy code and the comments in it. Review and
correct before merge.

## What this repo protects

This repo decides what every other Glunk Works repo's CI may do in one AWS account. That
account also holds the bug-bounty findings archive (third-party vulnerability data), the shared
OpenTofu state bucket and lock table, and the state and findings KMS keys. Every `.tf` change is
a behavior change, applied by hand with `tofu apply`.

## Trust boundaries

1. **GitHub OIDC token to AWS role.** Trust is the `sub` claim, matched with `StringEquals`.
   Anything that can change what subject a repo presents (a repo transfer, a renamed repo, a new
   Environment) changes who can assume a role, with no diff in this repo.
   A project whose apply role does not trust the branch subject (`apply_trusts_main` false,
   GB-D9) is assumable only through the subjects in its `extra_oidc_subjects`. Today those
   projects are bounty-infra and bedrock-serverless-rag, and their lists in `infra/variables.tf`
   hold Environment subjects only, so each of those roles is reachable only through jobs running
   under those Environments. The Environments' protection rules are settings in the consuming
   repo, outside this repo's code, so changing them changes who can assume the role with no diff
   here.
2. **PR-triggered code to credentials.** Workflow edits in a PR run in that PR. Only the
   read-only plan role is assumable from `:pull_request`. The bootstrap plan role (this repo's
   own plan) is assumable only from the `pr-plan` Environment subject.
3. **CI role to IAM.** Roles that can create roles are a path to account admin unless bounded.
4. **Plan role to state.** Plan roles read state, and state can hold secrets.
5. **Local apply.** Applied by a human with AWS SSO credentials. Nothing is applied by CI here.

## Threats and current controls

| Threat | Control | Residual |
|---|---|---|
| PR gains apply-capable credentials | Separate read-only plan role, trusting `:pull_request` unless the project sets `plan_trusts_pull_request = false`, plus its `extra_plan_oidc_subjects`. bounty-infra and bedrock-serverless-rag trust Environment subjects behind required-reviewer Environments (and bedrock-serverless-rag also the `main` ref) instead of `:pull_request` | For those two projects the control is the required-reviewer rule on bounty-infra's `infra-plan` Environment and on bedrock-serverless-rag's `pr-plan` Environment, a repository setting in each consuming repo that this repo neither manages as code nor checks (this repo's own `pr-plan` Environment is covered by the "A PR run obtains this repo's plan credentials" row). As read from the GitHub API during the architect review of PR #54, both Environments had `prevent_self_review` false, so a required reviewer who triggers a run waiting on the Environment can approve it themselves, and no deployment branch policy, so a run from any branch can request the Environment |
| Apply role reachable only through a consuming repo's Environments | Each such apply role trusts only its Environment subjects, matched with `StringEquals`, with `apply_trusts_main` false (GB-D9): bounty-infra's `environment:production` and `environment:scan`, and bedrock-serverless-rag's `environment:production` | The control holds only while each listed Environment keeps a required-reviewer rule and a deployment branch policy limited to `main`. Those settings live in the consuming repos, and this repo neither manages nor checks them. A missing or deleted Environment is recreated with no protection rules by the next run that names it. What each role holds: for bounty-infra, see the "CI role reads bounty-infra's pipeline secrets" row; for bedrock-serverless-rag, `bedrock_rag_workload_policy` in `infra/project_policies.tf` |
| Wildcard in a trust subject globs past the principal | `StringEquals`, no wildcards rendered | Both extra-subject lists are shape-checked per entry (an `environment:` name without leading or trailing whitespace, or a `ref:refs/` ref without whitespace), which also refuses `pull_request` in either list; the check does not prove a job presents the subject and does not refuse wildcard characters, which `StringEquals` compares literally |
| Transferred or renamed repo makes a dormant role assumable | Dormant roles removed (GB-D4) | Any entry in `var.projects` for a repo not yet in the org |
| A removed project's state outlives its roles | Retiring a Project in the README, run by hand after the apply that removes the roles | Nothing removes it automatically, and the versioned bucket keeps every noncurrent version until each is deleted by version id. A kept prefix stays readable and writable by the apply role of any future `var.projects` entry that reuses its key, and readable by that entry's plan role if it has one. The `tri-loop-dev/` and `resume-optimizer/` prefixes (entries removed in #41) have not yet been listed or decided |
| CI role escalates via IAM | Permissions boundary, role-path scope, `iam:PermissionsBoundary` condition (bedrock-rag only) | `UpdateAssumeRolePolicy` can still rewrite trust; the bedrock-serverless-rag apply role can also create an OpenSearch Serverless access policy whose index rule grants any principal data access on the `bedrock-rag-store` collection, and a policy created under a new name persists across destroy/apply until it is deleted by hand |
| PR-time or scanner role reads findings | Explicit Deny on findings bucket and key | The scanner writer role has no read Deny on the findings bucket or key: its reads of the findings bucket are bounded only by its `s3:GetObject` Allow scope (`roe/*`, `runs/*`) and its per-scan session policy, and it holds `kms:Decrypt` on the key |
| Scanner VM tampers with RoE data | Chained role, Deny on `PutObject` to `roe/*`, per-scan session policy | Depends on the session policy staying in the consuming repo |
| CI role reads bounty-infra's pipeline secrets | The `ReadOwnParameters` statement in `infra/project_policies.tf` grants `ssm:GetParameter` and `ssm:GetParameters` on `/bounty-infra/*` to the bounty-infra apply role only; the bounty-infra plan role holds no such grant, and the bootstrap plan role in `infra/bootstrap_plan_role.tf` denies `ssm:GetParameter*` on the path outright. There is no IAM KMS grant: the parameters use the AWS-managed `aws/ssm` key, whose key policy allows decryption only through SSM (GB-D8). The values are write-only (`value_wo`) and never in state (`infra/bounty_infra_secrets.tf`). The apply role trusts only the `environment:production` and `environment:scan` subjects, with `apply_trusts_main` false (GB-D9, `infra/variables.tf`) | The control rests on bounty-infra's `scan` and `production` Environments keeping a required-reviewer rule and a deployment branch policy limited to `main`, repository settings in bounty-infra that this repo neither manages as code nor checks. A loosened Environment hands out the whole apply role: the parameter reads, read and write of bounty-infra's state (`pipeline_state_policy`), and chaining into the scanner writer role (`AllowChainingIntoScannerWriter`). With the required-reviewer rule removed, any run on `main` that names the Environment gets the role with no approval; with the branch policy removed, a run from any branch can request the Environment, and approving it runs that branch's own workflow and code with the role; with both removed, a run from any branch gets the role with no approval. Also: the `aws/ssm` key policy lets any principal in the account decrypt through SSM, so any CI role later granted `ssm:GetParameter*` on the path can read the values, and the path-scoped grant is the only thing in this repo that limits which CI role can read them; principals outside this repo's IAM, such as the admin-sso permission set that `scripts/apply.ps1` uses, read them as well |
| A PR run obtains this repo's plan credentials | The immutable `environment:pr-plan` subject with `StringEquals`, the maintainer's required approval, and grants limited to the bootstrap state object, the state bucket's prefix list, the read-only describe of the state lock table and two data sources, with Denies on the findings archive and the `/bounty-infra/` parameters | Approving any run executes the PR's own code, meaning the workflow and everything under `infra/` (providers, the lock file, data sources), with the role's read credentials and the `BEDROCK_RAG_SOURCE_BUCKET_NAME` secret, and the run's log is public, where masking covers only exact strings; such code can publish the bootstrap state the role reads, which is the whole of this module's recorded configuration, holding the BR-D4-restricted bucket name and the account id though no secret parameter value (the parameters are write-only). The maintainer therefore reads the whole PR diff before approving. Also: a `pr-plan` Environment missing or deleted is recreated with no protection rules by the next run that names it, so the reviewer rule must exist whenever the role does. A Dependabot pull request that bumps an action used in `.github/workflows/bootstrap-plan.yml` (checkout, setup-opentofu or configure-aws-credentials) matches that workflow's own path filter and asks for a `pr-plan` run, and its diff shows only a changed commit SHA; approving that run executes the upstream action code between the old and new SHA with the plan role's OIDC token. Merging the PR runs nothing with that token, because the workflow triggers only on pull requests, but every later approved `pr-plan` run, on any PR, then executes the new code. The maintainer therefore reviews the upstream changes between the two SHAs before approving that run or merging the PR, and may merge without approving the run, since `bootstrap-plan` is not a required check |
| Plan role reads plaintext state | `encryption {}` planned per consumer (GB-D7) | Not wired for any project yet |
| Cross-repo literal drift (collection, budget, role path) | Documented in `infra/project_policies.tf` | Surfaces as AccessDenied at apply, not at plan |

## Out of scope

AWS account-level controls (SCPs, CloudTrail, break-glass), the contents of consuming repos, and
GitHub organization settings except where they change an OIDC subject.
