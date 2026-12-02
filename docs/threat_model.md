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
2. **PR-triggered code to credentials.** Workflow edits in a PR run in that PR. Only the
   read-only plan role is assumable from `:pull_request`.
3. **CI role to IAM.** Roles that can create roles are a path to account admin unless bounded.
4. **Plan role to state.** Plan roles read state, and state can hold secrets.
5. **Local apply.** Applied by a human with AWS SSO credentials. Nothing is applied by CI here.

## Threats and current controls

| Threat | Control | Residual |
|---|---|---|
| PR gains apply-capable credentials | Separate read-only plan role, trusting `:pull_request` unless the project sets `plan_trusts_pull_request = false`, plus its `extra_plan_oidc_subjects`. bounty-infra and bedrock-serverless-rag trust Environment subjects behind required-reviewer Environments (and bedrock-serverless-rag also the `main` ref) instead of `:pull_request` | None known |
| Wildcard in a trust subject globs past the principal | `StringEquals`, no wildcards rendered | Both extra-subject lists are shape-checked per entry (an `environment:` name without leading or trailing whitespace, or a `ref:refs/` ref without whitespace), which also refuses `pull_request` in either list; the check does not prove a job presents the subject and does not refuse wildcard characters, which `StringEquals` compares literally |
| Transferred or renamed repo makes a dormant role assumable | Dormant roles removed (GB-D4) | Any entry in `var.projects` for a repo not yet in the org |
| CI role escalates via IAM | Permissions boundary, role-path scope, `iam:PermissionsBoundary` condition (bedrock-rag only) | `UpdateAssumeRolePolicy` can still rewrite trust; the bedrock-serverless-rag apply role can also create an OpenSearch Serverless access policy whose index rule grants any principal data access on the `bedrock-rag-store` collection, and a policy created under a new name persists across destroy/apply until it is deleted by hand |
| PR-time or scanner role reads findings | Explicit Deny on findings bucket and key | The scanner writer role has no read Deny on the findings bucket or key: its reads of the findings bucket are bounded only by its `s3:GetObject` Allow scope (`roe/*`, `runs/*`) and its per-scan session policy, and it holds `kms:Decrypt` on the key |
| Scanner VM tampers with RoE data | Chained role, Deny on `PutObject` to `roe/*`, per-scan session policy | Depends on the session policy staying in the consuming repo |
| Plan role reads plaintext state | `encryption {}` planned per consumer (GB-D7) | Not wired for any project yet |
| Cross-repo literal drift (collection, budget, role path) | Documented in `infra/project_policies.tf` | Surfaces as AccessDenied at apply, not at plan |

## Out of scope

AWS account-level controls (SCPs, CloudTrail, break-glass), the contents of consuming repos, and
GitHub organization settings except where they change an OIDC subject.
