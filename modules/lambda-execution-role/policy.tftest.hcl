# The role's inline policy is the CloudWatch Logs grants for the function's log
# group plus the caller's statements. Mocked provider, so no AWS credentials.

mock_provider "aws" {}

run "policy_is_log_grants_then_caller_statements" {
  command = plan

  variables {
    app_name   = "svc"
    aws_region = "eu-west-1"
    extra_policy_statements = [
      { Action = ["s3:GetObject"], Effect = "Allow", Resource = "arn:aws:s3:::b/*" }
    ]
  }

  assert {
    condition     = aws_iam_role.lambda.name == "svc-lambda-role" && aws_iam_role_policy.lambda.name == "svc-lambda-policy"
    error_message = "role and policy names are the ones rust-lambda-service always used"
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.lambda.policy).Statement[0].Resource == "arn:aws:logs:eu-west-1:*:log-group:/aws/lambda/svc:*"
    error_message = "the first statement grants writes to the function's own log group"
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.lambda.policy).Statement[2].Action == ["s3:GetObject"]
    error_message = "the caller's statements follow the log grants"
  }
}

# Statements of different shapes sit side by side (shared-terraform#28): one
# with a Condition beside one without, a list Resource beside a string one.
# list(any) would demand a single object type and refuse this at plan.
run "statements_of_different_shapes" {
  command = plan

  variables {
    app_name = "svc"
    extra_policy_statements = [
      {
        Action    = ["dynamodb:GetItem", "dynamodb:UpdateItem"]
        Effect    = "Allow"
        Resource  = "arn:aws:dynamodb:us-east-1:123456789012:table/t"
        Condition = { "ForAllValues:StringLike" = { "dynamodb:LeadingKeys" = ["u#*"] } }
      },
      {
        Action   = "dynamodb:Query"
        Effect   = "Allow"
        Resource = ["arn:aws:dynamodb:us-east-1:123456789012:table/t/index/i"]
      },
    ]
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.lambda.policy).Statement[2].Condition == { "ForAllValues:StringLike" = { "dynamodb:LeadingKeys" = ["u#*"] } }
    error_message = "the conditioned statement keeps its Condition"
  }

  assert {
    condition     = !contains(keys(jsondecode(aws_iam_role_policy.lambda.policy).Statement[3]), "Condition")
    error_message = "the unconditioned statement gets no Condition key (not even a null one)"
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.lambda.policy).Statement[3].Resource == ["arn:aws:dynamodb:us-east-1:123456789012:table/t/index/i"]
    error_message = "a list Resource stays a list beside a string one"
  }
}

run "a_single_statement_not_in_a_list_is_refused" {
  command = plan

  variables {
    app_name                = "svc"
    extra_policy_statements = { Action = "s3:GetObject", Effect = "Allow", Resource = "*" }
  }

  expect_failures = [var.extra_policy_statements]
}

run "a_non_object_statement_is_refused" {
  command = plan

  variables {
    app_name                = "svc"
    extra_policy_statements = ["s3:GetObject"]
  }

  expect_failures = [var.extra_policy_statements]
}
