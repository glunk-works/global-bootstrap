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
       use_lockfile   = true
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

`bootstrap-plan` is not a required check on `main`: the required checks are `validate`, `architect-review` and `verify / verify`. The dev App arms auto-merge on the PRs it opens, so once the code-owner approval is given and those checks are green, a PR merges whether or not a `bootstrap-plan` run was approved, completed or read. So when a PR description asks for plan evidence (asks the maintainer to approve the run and read its result before merging), the maintainer gives the code-owner approval only after a completed `bootstrap-plan` run on the PR's current head commit has been read. These are not evidence, and the PR is not approved on any of them: a failed run, a cancelled run, an empty run, a run still waiting on the Environment approval, a run on an earlier head commit, and no run at all on the current head (the workflow runs only for changes under `infra/` or to its own file, and a new push cancels the run in progress). Main's approval rule dismisses an approval when a new commit is pushed and requires approval of the most recent push, so the code-owner approval is always tied to the head it was given on and auto-merge may stay armed: after a push the earlier approval is gone, and the maintainer approves again only after reading such a run on the new head. If none can be read, the maintainer requests changes instead of approving, except on a PR the plan-role carve-out below covers. The carve-out is decided by the PR's diff, not by its description. `infra/bootstrap_plan_role.tf` says a change to the plan role takes effect only after the hand apply: a PR that adds a grant its own run needs fails that run until the apply, and a trust-policy change is not tested by its own pre-apply run. For both, the check is the re-run after the apply. On a PR whose diff makes such a change, the maintainer reads the whole diff as usual, does not hold the code-owner approval for an evidence run even when the description asks for one, and treats that post-apply re-run as the PR's plan check. A description's request adds to the rule above and relaxes none of it: the maintainer still reads the whole PR diff before approving the run, is never obliged to approve a run because a description asks for one, and, when they decline to approve it because of what they read in the diff, withholds the code-owner approval instead. On a PR the carve-out covers, a run left unapproved only because it cannot yet serve as evidence is not such a decline and does not hold the code-owner approval.

One-time setup by the maintainer:

1. Create the `pr-plan` Environment with the maintainer as required reviewer before any PR carrying this workflow is opened (a run naming a missing Environment creates it unprotected), and confirm it still carries that rule before the apply that creates the role.
2. After that apply, set its two secrets: `AWS_PLAN_ROLE_ARN` (from the `bootstrap_plan_role_arn` output) and `BEDROCK_RAG_SOURCE_BUCKET_NAME`.

---

## Application Integration Guide

To connect your application repositories (e.g., `example-app`) to this global infrastructure, you must configure their state backends and CI/CD pipelines.

### 1. Adding a New Project to Bootstrap

Before a pipeline can run, it must be authorized.

1. Open `infra/variables.tf` in this repository.
2. Add a new entry to the `projects` map. An entry carries `repo_name` and, optionally, the trust settings documented in the comments on the variable (`plan_role`, `extra_oidc_subjects`, `apply_trusts_main`, `extra_plan_oidc_subjects`, `plan_trusts_pull_request` and `oidc_subject_prefix`). It holds no IAM actions or workload grants.
3. Add the project's least-privilege grants in `infra/project_policies.tf`, as its own `aws_iam_policy` plus an `aws_iam_role_policy_attachment` to the generated apply role (`aws_iam_role.github_actions_role`, indexed by the project's map key); `bounty_infra_policy` and `bounty_infra_attach` are the example. A project with `plan_role = true` also gets a read-only plan role (`aws_iam_role.github_actions_plan_role`): add its read-only policy and an attachment to that role in `infra/plan_roles.tf` (`bedrock_rag_plan_policy` and `bedrock_rag_plan_attach` are the example of read-only grants), and give it a Deny on the findings bucket and its key, either inside the plan policy (as bounty-infra does: `bounty_infra_plan_policy` holds only that Deny) or as a standalone Deny policy attached to both roles (as bedrock-serverless-rag does with `bedrock_rag_findings_deny`, which lives in `infra/project_policies.tf`, its plan-role attachment in `infra/plan_roles.tf`).
4. Merge the `projects` entry in `infra/variables.tf`, the project's apply-role policy in `infra/project_policies.tf` and, for a project with `plan_role = true`, its plan-role policy in `infra/plan_roles.tf` through one PR, then run [Routine apply](#routine-apply) from an up-to-date `main` to generate the new IAM Role.
5. Note the generated Role ARN from the `github_actions_role_arns` output. A project with `plan_role = true` gets its plan role ARN from the separate `github_actions_plan_role_arns` output (`infra/outputs.tf`).

### 2. Application `backend.tf`

In your application repository, create a `backend.tf` file (typically inside an `infrastructure/` folder). **Crucial:** Ensure the `key` includes a folder prefix unique to that project to prevent state file collisions.

```hcl
terraform {
  backend "s3" {
    bucket         = "glunk-works-tofu-state-12345"
    key            = "example-app/terraform.tfstate" # Must be unique per project!
    region         = "us-east-1"
    use_lockfile   = true
    dynamodb_table = "global-tofu-lock"
    encrypt        = true
  }
}
```

During the locking migration recorded in GB-D13 (`docs/decisions.md`), the backend holds both the S3 lock file (`use_lockfile`) and the DynamoDB lock (`dynamodb_table`). `use_lockfile` needs OpenTofu 1.10 or later.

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
          role-to-assume: arn:aws:iam::123456789012:role/github-actions-example-app
          aws-region: us-east-1

      - name: Setup OpenTofu
        uses: opentofu/setup-opentofu@v1

      - name: Tofu Init & Apply
        working-directory: ./infrastructure
        run: |
          tofu init
          tofu apply -auto-approve
```

### 4. Retiring a Project

Removing a project's entry deletes its IAM roles, not its state. The objects under its key prefix stay in the state bucket, and state can hold secrets (trust boundary 4 in [`docs/threat_model.md`](docs/threat_model.md)), so do not paste listing output into an issue or PR. A kept prefix is also a standing grant to whatever reuses its key: a later `var.projects` entry with the same key gets read and write on everything under it through its apply role, and read through its plan role if it has one.

1. Through a PR, remove the project's entry from `var.projects` in `infra/variables.tf` and every resource that names its key: its workload policy and attachments in `infra/project_policies.tf`, any plan-role policy or attachment in `infra/plan_roles.tf`, and any other reference indexed by that key (find them with `git grep` for the quoted key under `infra/`). Then run [Routine apply](#routine-apply), which deletes the roles and policies but not the state.
2. As the maintainer with the `admin-sso` profile, list every object version and delete marker under the project's prefix. The bucket is versioned, so `aws s3 ls` shows only current objects and is not enough. Take the bucket name from `tofu -chdir=infra output -raw state_bucket_name`:

   ```bash
   aws s3api list-object-versions --bucket BUCKET --prefix PROJECT/
   ```

   For a project whose backend used `use_lockfile` (GB-D13 phase one or later), the listing also shows the lock file's entries: a key ending in `.tflock` beside the state key, with one noncurrent version and one delete marker per lock cycle. A project whose backend never used `use_lockfile` has none. Step 4 deletes them by version id like every other listed version, if the state is being deleted.

   Also list the lock table's items for that prefix (the digest item is named `BUCKET/PROJECT/terraform.tfstate-md5`):

   ```bash
   aws dynamodb scan --table-name global-tofu-lock \
     --filter-expression "begins_with(LockID, :p)" \
     --expression-attribute-values '{":p": {"S": "BUCKET/PROJECT/"}}'
   ```

3. Decide. Keep the state if the project may return or its resources may still exist in AWS, since the state is the only record of what the project created and may still own. Otherwise delete it. A key whose state is kept is never reused in `var.projects` for a different repository, because the new entry's apply role could read and overwrite that state, and a plan role it opted into could read it.
4. To delete, remove each listed version and each delete marker by its version id. A delete without a version id only adds a delete marker on this versioned bucket and leaves every earlier version readable:

   ```bash
   aws s3api delete-object --bucket BUCKET --key KEY --version-id VERSION_ID
   ```

   (`aws s3api delete-objects` takes the same entries in batches.) Then delete the project's `-md5` digest item from the lock table, so a later project reusing the key does not fail init on a stale checksum:

   ```bash
   aws dynamodb delete-item --table-name global-tofu-lock \
     --key '{"LockID": {"S": "BUCKET/PROJECT/terraform.tfstate-md5"}}'
   ```

5. Re-run the listing from step 2 and confirm nothing is left under the prefix, then update the residual in `docs/threat_model.md` for the outcome.
