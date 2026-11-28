# image_tag_mutability (amber-git-service#55): the created ECR repo's tag
# mutability follows the input, MUTABLE by default. Mocked providers, so this
# needs no AWS credentials.

mock_provider "aws" {
  # local.azs slices the first two names; a mock's empty list can't be sliced.
  override_data {
    target = data.aws_availability_zones.available
    values = { names = ["us-east-1a", "us-east-1b"] }
  }
}

mock_provider "aws" {
  alias = "parent_dns"
}

variables {
  name_prefix    = "svc"
  region         = "us-east-1"
  vpc_cidr       = "10.42.0.0/16"
  domain_name    = "svc.example.com"
  parent_zone_id = ""
  container_name = "svc"
}

run "default_keeps_tags_mutable" {
  command = plan

  # Only the repo: the rest of the stack is not under test.
  plan_options {
    target = [aws_ecr_repository.this]
  }

  assert {
    condition     = aws_ecr_repository.this.image_tag_mutability == "MUTABLE"
    error_message = "by default the ECR repo's tags stay mutable"
  }
}

run "immutable_makes_the_repo_refuse_moving_a_tag" {
  command = plan

  plan_options {
    target = [aws_ecr_repository.this]
  }

  variables {
    image_tag_mutability = "IMMUTABLE"
  }

  assert {
    condition     = aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE"
    error_message = "image_tag_mutability = IMMUTABLE makes the ECR repo's tags immutable"
  }
}

run "anything_else_is_refused_at_plan" {
  command = plan

  plan_options {
    target = [aws_ecr_repository.this]
  }

  variables {
    image_tag_mutability = "immutable"
  }

  expect_failures = [var.image_tag_mutability]
}
