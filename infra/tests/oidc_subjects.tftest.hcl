# Regression tests for the per-entry shape validations on var.projects' two extra-subject
# lists (#74). Run with `tofu -chdir=infra init -backend=false && tofu -chdir=infra test`;
# no AWS credentials are needed: the provider is mocked and every run only plans.
#
# Every run that overrides `projects` repeats both committed keys with their committed values,
# because several files index both keys directly, and changes only the tested list entry. Three
# runs also set the named trust flag: `environment_and_ref_entries_pass` (apply list and
# `apply_trusts_main`: the pass case trusts the branch subject alongside the new entries),
# `apply_list_rejects_empty_with_trust_flag_default` (apply list and `apply_trusts_main`) and
# `plan_list_rejects_empty_with_trust_flag_default` (plan list and `plan_trusts_pull_request`):
# the two empty-string cases show the shape check holds even with the trust flag at its default
# of true.

mock_provider "aws" {
  # Without a well-formed ARN the mock gives each policy a random one at plan time, and the
  # provider rejects every policy attachment's policy_arn.
  mock_resource "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::123456789012:policy/placeholder"
    }
  }
}

# Obvious dummies for every required root variable. A mocked-provider test sends nothing
# anywhere, so this is not the real-secret-from-a-file case bounty_infra_secrets.tf forbids.
variables {
  bootstrap_bucket_name          = "placeholder-bootstrap-bucket"
  findings_bucket_name           = "placeholder-findings-bucket"
  github_organization            = "placeholder-org"
  bedrock_rag_source_bucket_name = "placeholder-rag-source-bucket"
  bounty_infra_vultr_api_key     = "placeholder-not-a-real-key"
  bounty_infra_operator_ssh_key  = "placeholder-not-a-real-key"
}

# The committed default projects plan cleanly.
run "committed_defaults_pass" {
  command = plan
}

# Both accepted shapes in the apply list, with the branch subject trusted.
run "environment_and_ref_entries_pass" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production", "ref:refs/tags/v1"]
        apply_trusts_main        = true
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }
}

# Apply list, trust flag at its committed false: empty string.
run "apply_list_rejects_1" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = [""]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list, trust flag at its committed false: two spaces.
run "apply_list_rejects_2" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["  "]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list, trust flag at its committed false: no context prefix.
run "apply_list_rejects_3" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list, trust flag at its committed false: environment: with no name.
run "apply_list_rejects_4" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list, trust flag at its committed false: ref: with no ref.
run "apply_list_rejects_5" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["ref:"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list, trust flag at its committed false: trailing space after environment name.
run "apply_list_rejects_6" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production "]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list, trust flag at its committed false: ref: without refs/.
run "apply_list_rejects_7" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["ref:main"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list, trust flag at its committed false: pull_request context.
run "apply_list_rejects_8" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["pull_request"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list, trust flag at its committed false: space right after `environment:`.
run "apply_list_rejects_9" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment: production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list, trust flag at its committed false: nothing after `ref:refs/`.
run "apply_list_rejects_10" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["ref:refs/"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list, trust flag at its committed false: embedded newline.
run "apply_list_rejects_11" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production\nscan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Apply list: an empty string is refused even with apply_trusts_main = true.
run "apply_list_rejects_empty_with_trust_flag_default" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = [""]
        apply_trusts_main        = true
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/heads/main", "environment:pr-plan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: empty string.
run "plan_list_rejects_1" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = [""]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: two spaces.
run "plan_list_rejects_2" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["  "]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: no context prefix.
run "plan_list_rejects_3" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["production"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: environment: with no name.
run "plan_list_rejects_4" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: ref: with no ref.
run "plan_list_rejects_5" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: trailing space after environment name.
run "plan_list_rejects_6" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:production "]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: ref: without refs/.
run "plan_list_rejects_7" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:main"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: pull_request context.
run "plan_list_rejects_8" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["pull_request"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: space right after `environment:`.
run "plan_list_rejects_9" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment: production"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: nothing after `ref:refs/`.
run "plan_list_rejects_10" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["ref:refs/"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list, trust flag at its committed false: embedded newline.
run "plan_list_rejects_11" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:production\nscan"]
        plan_trusts_pull_request = false
      }
    }
  }

  expect_failures = [var.projects]
}

# Plan list: an empty string is refused even with plan_trusts_pull_request = true.
run "plan_list_rejects_empty_with_trust_flag_default" {
  command = plan

  variables {
    projects = {
      "bounty-infra" = {
        repo_name                = "bounty-infra"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bounty-infra@1257336927"
        extra_oidc_subjects      = ["environment:production", "environment:scan"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = ["environment:infra-plan"]
        plan_trusts_pull_request = false
      }
      "bedrock-serverless-rag" = {
        repo_name                = "bedrock-serverless-rag"
        plan_role                = true
        oidc_subject_prefix      = "repo:glunk-works@295891085/bedrock-serverless-rag@1253604712"
        extra_oidc_subjects      = ["environment:production"]
        apply_trusts_main        = false
        extra_plan_oidc_subjects = [""]
        plan_trusts_pull_request = true
      }
    }
  }

  expect_failures = [var.projects]
}
