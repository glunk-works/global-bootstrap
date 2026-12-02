# The non-secret, public values OpenTofu loads automatically for every
# `tofu -chdir=infra` plan and apply (scripts/apply.ps1 relies on this).
#
# findings_bucket_name is the deployed findings archive's name. It differs from the variable's
# default in variables.tf, which is kept for a fresh bootstrap; without this line a plan
# replaces the findings bucket under the default name.
#
# bedrock_rag_source_bucket_name is restricted (BR-D4) and never goes in this file; neither do
# the two bounty_infra_* secrets. scripts/apply.ps1 supplies all three as TF_VAR_ values.
bootstrap_bucket_name = "glunk-works-tofu-state-00042"
findings_bucket_name  = "seuss-bounty-infra-findings"
github_organization   = "glunk-works"
