# Global Bootstrap

This repository contains the foundational OpenTofu infrastructure for the Glunk Works organization. It is bootstrapped once locally to provision the core state-tracking and security resources required by all other projects, and is then applied locally after each merge (see [Routine apply](#routine-apply)).

## Architecture

* **AWS S3:** A versioned, encrypted bucket to store OpenTofu `.tfstate` files securely.
* **AWS DynamoDB:** A serverless lock table to prevent concurrent state modifications.
* **AWS IAM & OIDC:** A trust relationship allowing GitHub Actions to assume least-privilege, dynamically generated roles for each repository in the organization.

## Security, roadmap and decisions

The threat model, with its trust boundaries, controls and known residuals, lives in
[docs/threat_model.md](docs/threat_model.md); this README does not restate it. Planned work is in
[docs/roadmap.md](docs/roadmap.md) and the GitHub issues and milestones, and the reasoning behind
past changes is in [docs/decisions.md](docs/decisions.md).

---

## Usage Instructions: Phase 1 (Local Bootstrap)

*This is the one-time first bootstrap of the state bucket and backend, already done for this organization and not to be rerun against it. Every later apply uses [Routine apply](#routine-apply).*

Because this repository manages the state storage for the entire organization, it does not start with a remote backend. It must be executed from your local development environment first.

1. Clone the repository.
2. Authenticate your local terminal with AWS. If you are using AWS Identity Center (SSO), refresh your credentials by running:

   ```bash
   aws sso login
   ```

   *(If using standard IAM keys, ensure your profile is active via `aws configure` or `export AWS_PROFILE=your-profile`).*

3. Initialize the OpenTofu directory:

   ```bash
   tofu -chdir=infra init
   ```

4. Review the plan and apply, providing the required variables:

   ```bash
   tofu -chdir=infra apply -var="bootstrap_bucket_name=glunk-works-tofu-state-12345" -var="github_organization=glunk-works"
   ```

   A fresh bootstrap has no S3 backend yet and no `origin/main` to match, so it cannot use the
   script: every plan and apply also needs `TF_VAR_bedrock_rag_source_bucket_name` (restricted,
   not secret; see its variable in `infra/variables.tf`) and the two `TF_VAR_bounty_infra_*`
   secret values, set by hand from a prompt that does not echo; see the header of
   `infra/bounty_infra_secrets.tf`.

   `findings_bucket_name` has no default and comes only from `infra/terraform.tfvars`, so a fresh
   bootstrap of another organization edits that line in `infra/terraform.tfvars` first.

**Important:** The S3 bucket name must be globally unique across all of AWS.

---

## Usage Instructions: Phase 2 (State Migration)

*This is the one-time first bootstrap of the state bucket and backend, already done for this organization and not to be rerun against it. Every later apply uses [Routine apply](#routine-apply).*

Once the initial `tofu apply` is successful, your state file is sitting locally on your machine. You must migrate it to the newly created S3 bucket to ensure it is backed up and encrypted.

1. In this repository, create a new file named `infra/backend.tf`.
2. Add the following configuration, replacing the bucket name with the exact name you provided in Phase 1:

   ```hcl
   terraform {
     backend "s3" {
       bucket         = "glunk-works-tofu-state-12345" # Update this!
       key            = "bootstrap/global-bootstrap.tfstate"
       region         = "us-east-1"
       dynamodb_table = "global-tofu-lock"
       encrypt        = true
     }
   }
   ```

3. Run the initialization command again to trigger the migration:

   ```bash
   tofu -chdir=infra init
   ```

4. OpenTofu will detect the new backend and ask: *"Do you want to copy existing state to the new backend?"* Type `yes`.
5. Once complete, you may safely delete the local `infra/terraform.tfstate` file.

---

## Routine apply

After each merge, apply `infra/` from a clean, up-to-date checkout of `main`, as a human at a console:

```powershell
git pull; pwsh scripts/apply.ps1
```

The script refuses a dirty tree or a `HEAD` other than `origin/main`, plans to a temp file, asks for an explicit `yes` and applies exactly that plan.

* It prompts for the restricted `bedrock_rag_source_bucket_name` on the first run only (stored in `.config/global-bootstrap/apply.json` under your home directory), and for the two bounty-infra secrets only with `-Rotate` or when a parameter does not exist yet; otherwise it reads them from SSM Parameter Store.
* `-Rotate` prompts for both secrets with no echo, after the `value_wo_version` bump has merged. Prompted values are single-line, and the operator key is one SSH public key line.
* It needs PowerShell 7.2 or later, OpenTofu 1.11 or later and the AWS CLI with the `admin-sso` profile.
* A process killed outright (the window closed, the process ended from outside) runs no cleanup and can leave its plan file in your temp directory.

---

## PR plan

PRs that touch `infra/` run `bootstrap-plan`, which waits for the maintainer's approval in the `pr-plan` Environment and then prints a `-refresh=false` plan in its job log. It never applies, and the plan `scripts/apply.ps1` shows remains the one to apply from. Approving a run executes the PR's own workflow and `infra/` code with the role's credentials, so read the whole PR diff before approving. See the [threat model](docs/threat_model.md).

One-time setup by the maintainer:

1. Create the `pr-plan` Environment with the maintainer as required reviewer before any PR carrying this workflow is opened (a run naming a missing Environment creates it unprotected), and confirm it still carries that rule before the apply that creates the role.
2. After that apply, set its two secrets: `AWS_PLAN_ROLE_ARN` (from the `bootstrap_plan_role_arn` output) and `BEDROCK_RAG_SOURCE_BUCKET_NAME`.

---

## Application Integration Guide

To connect your application repositories (e.g., `tri-loop-dev`, `resume-optimizer`) to this global infrastructure, you must configure their state backends and CI/CD pipelines.

### 1. Adding a New Project to Bootstrap

Before a pipeline can run, it must be authorized.

1. Open `infra/variables.tf` in this repository.
2. Add a new block to the `projects` map specifying the repository name and the strictly allowed IAM actions.
3. Merge the `projects` change to `infra/variables.tf` through a PR, then run [Routine apply](#routine-apply) from an up-to-date `main` to generate the new IAM Role.
4. Note the generated Role ARN from the output.

### 2. Application `backend.tf`

In your application repository, create a `backend.tf` file (typically inside an `infrastructure/` folder). **Crucial:** Ensure the `key` includes a folder prefix unique to that project to prevent state file collisions.

```hcl
terraform {
  backend "s3" {
    bucket         = "glunk-works-tofu-state-12345"
    key            = "tri-loop-dev/terraform.tfstate" # Must be unique per project!
    region         = "us-east-1"
    dynamodb_table = "global-tofu-lock"
    encrypt        = true
  }
}
```

### 3. Application GitHub Actions Workflow

In your application repository, configure your GitHub Actions workflow (`.github/workflows/deploy.yml`) to assume the dynamically generated OIDC role.

**Note:** The `id-token: write` permission is strictly required for OIDC to function.

```yaml
name: OpenTofu Deploy
on:
  push:
    branches: [ "main" ]

permissions:
  id-token: write # Required for AWS OIDC authentication
  contents: read

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout Code
        uses: actions/checkout@v4

      - name: Configure AWS Credentials
        uses: aws-actions/configure-aws-credentials@v4
        with:
          # Replace with the exact ARN outputted by global-bootstrap
          role-to-assume: arn:aws:iam::123456789012:role/github-actions-tri-loop
          aws-region: us-east-1

      - name: Setup OpenTofu
        uses: opentofu/setup-opentofu@v1

      - name: Tofu Init & Apply
        working-directory: ./infrastructure
        run: |
          tofu init
          tofu apply -auto-approve
```
