# Next steps

**Now:** S1 (Pipeline guardrails and IAM hardening) — implementing; #17, #74, #6 and #89 merged; #30 respec in flight.

**Just done:**
- Lanes merged: #86 (#17), #87 (#74), #92 (#6) and #96 (#89, `scripts/apply.ps1`). #86 and #92 are applied in AWS through the new script (`fd9d1fa`); #87 needed no apply.
- Guardrail fixes: #93 lets ship arm auto-merge; #95 brings `scripts/` under the review gate; #98 pins the deployed findings bucket name in `infra/terraform.tfvars`, after the script's first plan would have replaced the findings bucket (declined, nothing applied).
- Manual tests of `scripts/apply.ps1` run on the maintainer's host and recorded on #96.
- #30 rewritten to trust only the immutable `environment:pr-plan` subject; the repo's `use_immutable_subject` is on, and the `pr-plan` Environment has the maintainer as its only reviewer.
- Review findings folded or combined (#100, #101, #102, #103) and the five findings issues closed; plan-sprint placed #100 and #103 in S1, #101 and #102 in S3 (steps 9 and 10), and left #7 and #71 unmilestoned.

**Next:** task #30 — review the #30 respec when its spec session reports (the role must trust exactly `repo:glunk-works@295891085/global-bootstrap@1277277084:environment:pr-plan`, and the plan job must run in `pr-plan`), then prep it as a lane after the maintainer reacts; run #100 as a parallel lane once the maintainer reacts on #100 and approves its spec; #103 follows #30 because both edit `infra/main.tf` and `infra/variables.tf`. #43, #44 and #68 each need the maintainer's reaction on the issue before a spec. Model: opus (architect) for this driver session, which reviews specs, preps lanes and hands over `wowl` commands, never building; sonnet (coder) for each lane.

**HITL Gate: OPEN** — driver session: on resume, state the S1 lane order (#30 and #100 in parallel, then #103; #43, #44 and #68 await the maintainer's reaction on each issue) and wait for the maintainer's go; the driver never builds a task itself.

**Pointers:** roadmap `docs/roadmap.md`; sprint plan https://github.com/glunk-works/global-bootstrap/milestone/1
