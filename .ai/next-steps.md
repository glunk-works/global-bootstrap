# Next steps

**Now:** S4 (Lock-file and CI checks), `implementing`, anchored on milestone 4 (task #160).

**Just done:**
- S4 first wave and second wave merged: #172 (#123, read-only init in `validate`), #171 (#124, bounty_infra_policy test), #170 (#106, S3 lock file beside DynamoDB; one-time `init -reconfigure` done, dual lock confirmed in the bucket's version listing), #175 (#152, plan job skipped on Dependabot PRs), #177 (#163, plan-evidence approval rule in README). `main` at e1684b6. Maintainer confirmed milestone 4 and its build order; first-anchor gate closed.
- Specs for #160 and #173 posted, reviewed by the driver and reacted. #160 needs three host-side `wow-publish` runs (change, throwaway wrong-hash commit, restore) and an approved `bootstrap-plan` run read before approval.
- #168 closed: the first apply after #162 planned no changes. #69 closed (already documented). #65 closed as decided (keep SSM parameters in the main root); #64 scope widened to record that tradeoff in GB-D8.
- Plan-sprint passes, all live, nothing staged (folded into this handoff): S2 (milestone 2) description rewritten into a readable build order (#13, #15, #14, #16, #64). Reviewer findings #173 and #174 kept as tasks and placed in S4 as steps 8 and 7 (`milestone-desc.sh` live ok); #71, #107, #132 stay unmilestoned.
- Critic pass: none by this session (driver, no code diff).

**Next:** task #160 — start S4 lanes for #160 (ci/pin-tofu-checksum, critics architect,security-critic) and #173 (docs/tflock-accumulation-note, critics architect,docs-consistency) with /way-of-working:lanes start, both specs reviewed and reacted; hand the #174 spec command once #160 merges. Model: opus (architect).

**HITL Gate: NONE OPEN** — next gate: the maintainer code-owner approval of each S4 lane PR

**Pointers:** roadmap `docs/roadmap.md`; sprint plan https://github.com/glunk-works/global-bootstrap/milestone/4
