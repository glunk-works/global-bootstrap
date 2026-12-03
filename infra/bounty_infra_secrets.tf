# ---------------------------------------------------------
# bounty-infra's pipeline secrets (SSM Parameter Store, GB-D8)
# ---------------------------------------------------------
# The parameters are declared here; their values never are. Each value is a write-only
# argument (value_wo): OpenTofu sends it to AWS and never stores it in state or a plan.
# The read grant is on the bounty-infra apply role only (project_policies.tf).
#
# The operator IP is not here: it changes with the operator's address, so it is a secret of
# bounty-infra's scan Environment, updated there without an apply.
#
# Supplying the values: the variables have no default, so every host plan and apply of this
# module needs both. Their real values are never set from a tfvars file (infra/terraform.tfvars
# included) or a CI variable; the PR plan workflow's placeholders are not values (see below).
# Both values are single-line; the operator key is one SSH public key in authorized_keys format.
#
# Routine apply: run scripts/apply.ps1. It reads both current values from SSM Parameter Store
# as admin-sso (through that permission set, not through a grant in this module) and sets them
# in its own process environment just before tofu runs, removing them when it exits, so
# nothing changes in AWS unless value_wo_version changed. To rotate, bump value_wo_version in
# a merged PR, then run the script with -Rotate, which prompts for the new values with no
# echo. An apply where a parameter does not exist yet (its backend exists but the parameter
# was never created, or was deleted to be recreated per the rule below) prompts the same way.
# The script's prompt is the rotation and creation path for both values; no other is needed.
#
# Fresh bootstrap (README Phase 1), which cannot use the script: set them by hand from a
# prompt that does not echo, for example in PowerShell:
#   $s = Read-Host -AsSecureString 'bounty_infra_vultr_api_key'
#   $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
#   $env:TF_VAR_bounty_infra_vultr_api_key = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b)
#   [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b)
#   ... (the same for the other one) ...
#   tofu apply
#   Remove-Item Env:TF_VAR_bounty_infra_*; Remove-Variable s, b
#
# A value is only rewritten when its value_wo_version changes: bump it on rotation. A null
# value_wo is not an option (the provider refuses the plan), which is why there is no
# default. validate.yml needs no values; the PR plan workflow (bootstrap-plan.yml) sets both
# variables to obvious placeholders (not values, the same case as the test file's dummies) and
# plans with -refresh=false, so it never reads either parameter and nothing it plans is applied.
#
# Never declare one of these through `value`, never use a placeholder `value` with
# lifecycle { ignore_changes = [value] }, and never `tofu import` one (delete and recreate
# instead): in each case the provider reads the parameter back on refresh, and the real
# value would land in state.

# The parameters use the AWS-managed aws/ssm key, which AWS creates on first use, so
# nothing here looks it up. Its key policy lets account principals decrypt only through
# SSM, so the ssm:GetParameter* grant is what decides who can read (GB-D8).

variable "bounty_infra_vultr_api_key" {
  description = "bounty-infra's Vultr API key, written to /bounty-infra/vultr_api_key. Write-only: never stored in state."
  type        = string
  sensitive   = true
  ephemeral   = true
}

variable "bounty_infra_operator_ssh_key" {
  description = "bounty-infra's operator SSH key, written to /bounty-infra/operator_ssh_key. Write-only: never stored in state."
  type        = string
  sensitive   = true
  ephemeral   = true
}

resource "aws_ssm_parameter" "bounty_infra_vultr_api_key" {
  name             = "/bounty-infra/vultr_api_key"
  type             = "SecureString"
  value_wo         = var.bounty_infra_vultr_api_key
  value_wo_version = 1
}

resource "aws_ssm_parameter" "bounty_infra_operator_ssh_key" {
  name             = "/bounty-infra/operator_ssh_key"
  type             = "SecureString"
  value_wo         = var.bounty_infra_operator_ssh_key
  value_wo_version = 1
}
