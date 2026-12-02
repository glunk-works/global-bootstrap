# The non-secret, public values OpenTofu loads automatically for every
# `tofu -chdir=infra` plan and apply (scripts/apply.ps1 relies on this).
#
# findings_bucket_name is the deployed findings archive's name. This line is the variable's only
# source (it has no default in variables.tf), so a non-interactive plan without it (one run with
# -input=false, as scripts/apply.ps1 runs its init, plan and apply) fails for a missing value
# rather than proposing a replacement; an interactive plan prompts for the value instead. A
# fresh bootstrap of a new archive edits this line. The bucket and its key also carry
# prevent_destroy, so a changed name fails at plan time.
#
# bedrock_rag_source_bucket_name is restricted (BR-D4) and never goes in this file; neither do
# the two bounty_infra_* secrets. scripts/apply.ps1 supplies all three as TF_VAR_ values.
bootstrap_bucket_name = "glunk-works-tofu-state-00042"
findings_bucket_name  = "seuss-bounty-infra-findings"
github_organization   = "glunk-works"
