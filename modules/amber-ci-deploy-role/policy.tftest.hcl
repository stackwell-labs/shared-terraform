# The allow is whole services on this account plus IAM read and PassRole on the
# named roles; the deny is always attached and covers every IAM write. Mocked
# provider: no AWS needed.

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
  allowed_services = ["sns", "lambda", "logs", "lambda"]
  pass_role_arns   = ["arn:aws:iam::653135933102:role/shriek-lambda-role"]
}

run "allow_is_services_iam_read_and_own_roles" {
  command = plan

  assert {
    condition     = [for s in data.aws_iam_policy_document.allow.statement : s.sid] == ["Services", "IamRead", "PassOwnRoles"]
    error_message = "the allow has exactly the services, IAM read and PassRole statements"
  }

  assert {
    condition     = data.aws_iam_policy_document.allow.statement[0].actions == toset(["lambda:*", "logs:*", "sns:*"])
    error_message = "each listed service is allowed whole, once"
  }

  assert {
    condition     = data.aws_iam_policy_document.allow.statement[1].actions == toset(["iam:Get*", "iam:List*"])
    error_message = "IAM is read only"
  }

  assert {
    condition = (
      data.aws_iam_policy_document.allow.statement[2].actions == toset(["iam:PassRole"]) &&
      data.aws_iam_policy_document.allow.statement[2].resources == toset(["arn:aws:iam::653135933102:role/shriek-lambda-role"])
    )
    error_message = "PassRole names only the given roles"
  }
}

run "no_pass_role_without_roles" {
  command = plan

  variables {
    pass_role_arns = []
  }

  assert {
    condition     = [for s in data.aws_iam_policy_document.allow.statement : s.sid] == ["Services", "IamRead"]
    error_message = "with no roles to pass, no PassRole statement"
  }
}

run "guardrail_is_attached_and_denies_iam_writes" {
  command = plan

  assert {
    condition     = aws_iam_role_policy.guardrail.name == "amber-ci-deploy-guardrail"
    error_message = "the guardrail is always attached"
  }

  assert {
    condition     = alltrue([for s in data.aws_iam_policy_document.guardrail.statement : s.effect == "Deny" && s.resources == toset(["*"])])
    error_message = "every guardrail statement is a Deny on every resource"
  }

  assert {
    condition = alltrue([
      for a in ["iam:Create*", "iam:Put*", "iam:Attach*", "iam:Update*", "iam:Delete*", "iam:Tag*"] :
      contains(data.aws_iam_policy_document.guardrail.statement[0].actions, a)
    ])
    error_message = "NoIamWrite covers role and policy creation, change and deletion"
  }

  assert {
    condition = toset([for s in data.aws_iam_policy_document.guardrail.statement : s.sid]) == toset([
      "NoIamWrite", "NoRoleAssumption", "NoDataDestruction", "NoKeyDestruction",
      "NoLogErasure", "NoForcedSecretDeletion", "NoZoneOrDomainLoss",
    ])
    error_message = "the guardrail keeps all of its statements"
  }
}

run "iam_in_allowed_services_rejected" {
  command = plan

  variables {
    allowed_services = ["lambda", "iam"]
  }

  expect_failures = [var.allowed_services]
}

run "sts_in_allowed_services_rejected" {
  command = plan

  variables {
    allowed_services = ["sts"]
  }

  expect_failures = [var.allowed_services]
}

run "empty_allowed_services_rejected" {
  command = plan

  variables {
    allowed_services = []
  }

  expect_failures = [var.allowed_services]
}

run "action_in_allowed_services_rejected" {
  command = plan

  variables {
    allowed_services = ["lambda:*"]
  }

  expect_failures = [var.allowed_services]
}

run "wildcard_pass_role_rejected" {
  command = plan

  variables {
    pass_role_arns = ["arn:aws:iam::653135933102:role/*"]
  }

  expect_failures = [var.pass_role_arns]
}
