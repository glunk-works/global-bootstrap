# Next steps

**Now:** S3 (Docs truth-up: threat model and decisions), `implementing`.

**Just done:**
- Plan-sprint pass: the five review-App findings issues kept as tasks; #118 and #136 placed in S3, #106, #123 and #124 in a new S4 (milestone 4, "Lock-file and CI checks"); #71, #107 and #132 left unmilestoned. Filed #138 (README integration guide, S3 after #42) and #152 (skip bootstrap-plan on Dependabot PRs, S4 after #123). Milestone 3 and 4 build orders edited live through `milestone-desc.sh`.
- S3 lanes merged: #42 (#139, 8b8bb45), #56 (#140, aca54ef), #130 (#142, cea114b; `validate.yml` published from the host), #101 (#144, 3ae7eda), #136 (#141, 9bf7a2a). Lanes cleaned up.
- Dependabot's first batch merged: #146 (442ffa1), #147 (5cb14bc), #148 (cfe9d32), #149 (2cf0330). Its `plan` check cannot pass on a Dependabot PR (no role ARN secret), which #152 addresses; configure-aws-credentials v6 OIDC sign-in is still unexercised until the next approved human `pr-plan` run.
- Findings issues #150 and #151 (and two more from #148's re-review) wait for the next plan-sprint findings pass; their overlap with #152 is a decline, the tofu checksum pin and `tofu_wrapper` findings are new.
- Critic pass: none by this session (no code diff of its own).

**Next:** task #138 — draft its spec with `/way-of-working:spec-task 138`, then start its lane once a maintainer reacts; the remaining S3 items follow the same spec-then-lane path in build order. Model: opus (architect).

**HITL Gate: NONE OPEN** — next gate: a maintainer reaction on the spec comment for #138 before its lane starts

**Pointers:** roadmap `docs/roadmap.md`; sprint plan https://github.com/glunk-works/global-bootstrap/milestone/3
