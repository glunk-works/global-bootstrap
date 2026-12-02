# The two non-secret, public values OpenTofu loads automatically for every
# `tofu -chdir=infra` plan and apply (scripts/apply.ps1 relies on this).
#
# bedrock_rag_source_bucket_name is restricted (BR-D4) and never goes in this file; neither do
# the two bounty_infra_* secrets. scripts/apply.ps1 supplies all three as TF_VAR_ values.
bootstrap_bucket_name = "glunk-works-tofu-state-00042"
github_organization   = "glunk-works"
