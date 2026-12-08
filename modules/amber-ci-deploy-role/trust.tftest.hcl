# The trust admits exactly one repo's one job on main, from amber-ci's issuer,
# and the account's provider is created once. Mocked provider: no AWS needed.

# A mocked policy document's json is random text, which aws_iam_role_policy
# refuses; give it a valid (empty) one.
mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  repo             = "shriek"
  allowed_services = ["lambda"]
}

run "trust_names_one_job_on_main_exactly" {
  command = plan

  assert {
    condition     = output.trust_subject == "repo:shriek:ref:refs/heads/main:job:deploy"
    error_message = "the default job is deploy, on main only"
  }

  assert {
    condition = anytrue([
      for c in data.aws_iam_policy_document.trust.statement[0].condition :
      c.variable == "amber-ci.stackwell.tech:sub" && c.test == "StringEquals" && length(c.values) == 1 && one(c.values) == "repo:shriek:ref:refs/heads/main:job:deploy"
    ])
    error_message = "the sub condition must be StringEquals on the one subject, so nothing in it is a wildcard"
  }

  assert {
    condition = anytrue([
      for c in data.aws_iam_policy_document.trust.statement[0].condition :
      c.variable == "amber-ci.stackwell.tech:aud" && c.test == "StringEquals" && length(c.values) == 1 && one(c.values) == "sts.amazonaws.com"
    ])
    error_message = "the aud condition must pin sts.amazonaws.com"
  }

  assert {
    condition     = data.aws_iam_policy_document.trust.statement[0].actions == toset(["sts:AssumeRoleWithWebIdentity"])
    error_message = "the trust allows web identity only"
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.amber_ci) == 1 && aws_iam_openid_connect_provider.amber_ci[0].url == "https://amber-ci.stackwell.tech"
    error_message = "with no oidc_provider_arn the module creates amber-ci's provider"
  }

  assert {
    condition     = aws_iam_role.deploy.name == "amber-ci-deploy"
    error_message = "the default role name is amber-ci-deploy"
  }
}

run "named_job" {
  command = plan

  variables {
    job = "deploy-web"
  }

  assert {
    condition     = output.trust_subject == "repo:shriek:ref:refs/heads/main:job:deploy-web"
    error_message = "the subject names the job given"
  }
}

run "existing_provider_is_reused" {
  command = plan

  variables {
    oidc_provider_arn = "arn:aws:iam::653135933102:oidc-provider/amber-ci.stackwell.tech"
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.amber_ci) == 0
    error_message = "a passed provider is not created again"
  }

  assert {
    condition     = output.oidc_provider_arn == "arn:aws:iam::653135933102:oidc-provider/amber-ci.stackwell.tech"
    error_message = "the trust names the passed provider"
  }
}

run "repo_with_owner_rejected" {
  command = plan

  variables {
    repo = "stackwell-labs/shriek"
  }

  expect_failures = [var.repo]
}

run "wildcard_job_rejected" {
  command = plan

  variables {
    job = "*"
  }

  expect_failures = [var.job]
}
