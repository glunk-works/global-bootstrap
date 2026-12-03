# global-bootstrap roadmap

Status last checked against `main` on 2026-12-03.

## Status

"Applied" below rests on one record. `scripts/apply.ps1` plans the whole `infra/` root against AWS, with no target and with a refresh. `.ai/next-steps.md` (commit `28a0d3b`) records that the apply for #108 (issue #30, commit `0dbd497`) planned 2 to add, 0 to change and 0 to destroy, so every `infra/` change merged before #108 was already in AWS at that plan. The cursor entry from commit `218bb10`, which records #86 and #92 as applied through the script, agrees. The repo records nothing about an apply after that one.

| Area | Status | Notes |
|---|---|---|
| State backend (S3 + DynamoDB lock) | Done | Applied locally, state migrated to S3 |
| GitHub OIDC apply roles, one per project | Done | `var.projects` in `infra/variables.tf` |
| Read-only PR-time plan roles | Done | Done for the two opted-in projects, bounty-infra and bedrock-serverless-rag. global-bootstrap's own plan role sits behind the `pr-plan` Environment (GB-D10, #30, `infra/bootstrap_plan_role.tf`); the repo records its apply plan (2 to add) but not the apply's result |
| bedrock-serverless-rag identity (S2-T0c) | Applied | On the basis above |
| State encryption key (BR-D22) | Key created, not wired | Consumers add their own `encryption {}` block |
| Repo CI (`tofu fmt` / `validate`) | Done | `validate.yml` (fmt, validate, `tofu test` and the parse-check of `scripts/apply.ps1`, #25 and #100), `architect-review-gate.yml` (the review gate behind the `architect-review` check), `devcontainer-image.yml` (#77) and `bootstrap-plan.yml` (global-bootstrap's own PR plan, #30) |
| Branch ruleset on `main` | Done | Declared in `.ai/project.yml`: `main-required-checks` (required checks `validate`, `architect-review` and `verify / verify`) and `protected-integration-branches` (deletion, non-fast-forward and pull request rules) |
| Findings-key KMS Deny on the bounty-infra plan role | Applied | On the basis above. #6 tracked it and #92 added it: `DenyBountyFindingsDataAccess` in `infra/plan_roles.tf` now denies `kms:*` on the findings key. #6 is now closed |
| Narrowing the `Resource = "*"` IAM grants | Applied | On the basis above. #31 (while narrowing bounty-infra's workload and plan policies) and #41 (with the unused project entries) removed `Resource = "*"` grants. The `Resource = "*"` Allow grants left in `infra/project_policies.tf` are kept on purpose, for the two reasons that file gives: the AOSS policy actions take no resource ARN, and the Bedrock knowledge-base and data-source create calls name a resource that does not exist before creation (the file marks this as inferred for `CreateDataSource`) |
| Environment-only apply-role trust | Applied | `apply_trusts_main` lets a project drop the branch subject, and bounty-infra does (GB-D9, #72). On the basis above |
| bounty-infra secrets in SSM Parameter Store | Applied | Read only by its apply role, with write-only values (GB-D8, #66, `infra/bounty_infra_secrets.tf`). On the basis above |
| Identity cutover to the code-owner review gate | Done | The App and maintainer identities are declared in `.ai/project.yml` (#38). Repo and CI configuration, nothing to apply |

## Sprints

Work is tracked as GitHub milestones; this file does not duplicate their task lists.

- [S1: Pipeline guardrails and IAM hardening](https://github.com/glunk-works/global-bootstrap/milestone/1): done, closing commit `20475aa`. Its two live checks (a `bootstrap-plan` run reaches a plan; bounty-infra still reads its SSM parameters) are deferred and tracked in #132
- [S2: bounty-infra findings governance](https://github.com/glunk-works/global-bootstrap/milestone/2)
- [S3: Docs truth-up: threat model and decisions](https://github.com/glunk-works/global-bootstrap/milestone/3): done, closing commit `291a7bd`
- [S4: Lock-file and CI checks](https://github.com/glunk-works/global-bootstrap/milestone/4)

## Next action

S3 is done; next is its archive and retro, then picking the next sprint (S2 and S4 are open). The live
pick-up point is in `.ai/next-steps.md`.
