# amber-ci-deploy-role
#
# The role a repo's amber-ci deploy job assumes (amber-ci ADR 0006; amber-ci
# docs/design.md §6 "Deploy jobs", decided on amber-ci#73). amber-ci mints the
# job a token at claim, and the job's AWS SDK assumes this role with it.
#
#   * Trust: amber-ci's issuer only, for one repo's one job on main. A branch
#     job never gets a token, and a token naming another repo or job is
#     refused (amber-ci#325).
#   * Allow: whole AWS services, named by the caller, on this account. Each
#     service has an account of its own, so the account is the boundary; a
#     per-resource list drifts from the stack it guards (social-graph#104).
#     Plus IAM read, which terraform's refresh needs, and iam:PassRole on the
#     stack's own execution roles only.
#   * Deny, always attached, whatever the allow says (D5: a deploy role never
#     holds irreversible authority): no IAM write, no role assumption, and no
#     deleting data, keys, logs, zones or domains. It also stands against a
#     policy attached out of band.
#
# No IAM write means this role, its policies and every IAM change the stack
# makes (its execution roles' grants) are applied by an admin from the box,
# never by the deploy. A plan that changes IAM fails the deploy.
#
# The module grants nothing service-specific beyond allowed_services. A stack
# with its own irreversible surface (drive's erasure keys) adds its own deny
# next to this module.

locals {
  # The issuer amber-ci signs as (amber-ci infra/issuer.tf). An IAM provider's
  # condition keys are its URL without the scheme.
  issuer = "amber-ci.stackwell.tech"

  subject = "repo:${var.repo}:ref:refs/heads/main:job:${var.job}"

  provider_arn = var.oidc_provider_arn == null ? aws_iam_openid_connect_provider.amber_ci[0].arn : var.oidc_provider_arn
}

resource "aws_iam_openid_connect_provider" "amber_ci" {
  count = var.oidc_provider_arn == null ? 1 : 0

  url            = "https://${local.issuer}"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [local.provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.issuer}:aud"
      values   = ["sts.amazonaws.com"]
    }
    # Exact: StringEquals, one value, so no character in it is a wildcard.
    condition {
      test     = "StringEquals"
      variable = "${local.issuer}:sub"
      values   = [local.subject]
    }
  }
}

resource "aws_iam_role" "deploy" {
  name                 = var.role_name
  assume_role_policy   = data.aws_iam_policy_document.trust.json
  description          = coalesce(var.role_description, "Assumed by amber-ci's ${var.job} job on ${var.repo}'s main to deploy.")
  max_session_duration = var.max_session_duration
}

data "aws_iam_policy_document" "allow" {
  statement {
    sid       = "Services"
    effect    = "Allow"
    actions   = [for s in sort(distinct(var.allowed_services)) : "${s}:*"]
    resources = ["*"]
  }

  statement {
    # Terraform refreshes the stack's roles and policies on every plan.
    sid       = "IamRead"
    effect    = "Allow"
    actions   = ["iam:Get*", "iam:List*"]
    resources = ["*"]
  }

  dynamic "statement" {
    for_each = length(var.pass_role_arns) > 0 ? [sort(distinct(var.pass_role_arns))] : []
    content {
      sid       = "PassOwnRoles"
      effect    = "Allow"
      actions   = ["iam:PassRole"]
      resources = statement.value
    }
  }
}

data "aws_iam_policy_document" "guardrail" {
  statement {
    # Every IAM write: roles, policies, users, groups, keys, providers. The
    # allow grants none, so this stands against one attached out of band.
    # PassRole is not a write and stays limited to pass_role_arns.
    sid    = "NoIamWrite"
    effect = "Deny"
    actions = [
      "iam:Add*", "iam:Attach*", "iam:Change*", "iam:Create*", "iam:Deactivate*",
      "iam:Delete*", "iam:Detach*", "iam:Disable*", "iam:Enable*", "iam:Put*",
      "iam:Remove*", "iam:Reset*", "iam:Resync*", "iam:Set*", "iam:Tag*",
      "iam:Untag*", "iam:Update*", "iam:Upload*",
    ]
    resources = ["*"]
  }

  statement {
    # A role whose trust names this one needs no allow here to be assumed, so
    # one that exists already would sit outside every other deny.
    sid       = "NoRoleAssumption"
    effect    = "Deny"
    actions   = ["sts:AssumeRole", "sts:AssumeRoot"]
    resources = ["*"]
  }

  statement {
    sid    = "NoDataDestruction"
    effect = "Deny"
    actions = [
      "dynamodb:DeleteTable", "dynamodb:DeleteBackup", "dynamodb:DeleteTableReplica",
      "s3:DeleteBucket", "s3:DeleteObjectVersion", "s3:PutLifecycleConfiguration",
      "rds:DeleteDBInstance", "rds:DeleteDBCluster", "rds:DeleteDBSnapshot",
      "rds:DeleteDBClusterSnapshot",
      "backup:DeleteRecoveryPoint", "backup:DeleteBackupVault",
    ]
    resources = ["*"]
  }

  statement {
    # Deleting or disabling a key loses what it sealed; a new key's or grant's
    # policy is whatever the commit says.
    sid    = "NoKeyDestruction"
    effect = "Deny"
    actions = [
      "kms:ScheduleKeyDeletion", "kms:DisableKey", "kms:DeleteImportedKeyMaterial",
      "kms:PutKeyPolicy", "kms:CreateGrant", "kms:CreateKey",
    ]
    resources = ["*"]
  }

  statement {
    # The record of what a deployed commit did outlives the commit.
    sid    = "NoLogErasure"
    effect = "Deny"
    actions = [
      "logs:DeleteLogGroup", "logs:DeleteLogStream",
      "cloudtrail:DeleteTrail", "cloudtrail:StopLogging",
    ]
    resources = ["*"]
  }

  statement {
    # A secret deleted with its recovery window can still be restored.
    sid       = "NoForcedSecretDeletion"
    effect    = "Deny"
    actions   = ["secretsmanager:DeleteSecret"]
    resources = ["*"]
    condition {
      test     = "Bool"
      variable = "secretsmanager:ForceDeleteWithoutRecovery"
      values   = ["true"]
    }
  }

  statement {
    # A recreated zone gets new name servers; a domain gone is gone.
    sid    = "NoZoneOrDomainLoss"
    effect = "Deny"
    actions = [
      "route53:DeleteHostedZone",
      "route53domains:DeleteDomain", "route53domains:TransferDomainToAnotherAwsAccount",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "allow" {
  name   = "${var.role_name}-allow"
  role   = aws_iam_role.deploy.id
  policy = data.aws_iam_policy_document.allow.json
}

resource "aws_iam_role_policy" "guardrail" {
  name   = "${var.role_name}-guardrail"
  role   = aws_iam_role.deploy.id
  policy = data.aws_iam_policy_document.guardrail.json
}
