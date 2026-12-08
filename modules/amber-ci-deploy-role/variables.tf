variable "repo" {
  description = "The amber-git repo whose main deploys through this role, as amber-ci names it in the token's sub (e.g. shriek)."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.repo))
    error_message = "repo must be an amber-git repo name, e.g. shriek: no owner, no slash."
  }
}

variable "job" {
  description = "The repo's [job.<name>] in .amber/ci.toml that deploys. Only that job's token, on main, can assume the role."
  type        = string
  default     = "deploy"

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.job))
    error_message = "job must be a job name from .amber/ci.toml (letters, digits, - and _)."
  }
}

variable "role_name" {
  description = "Name of the deploy role."
  type        = string
  default     = "amber-ci-deploy"
}

variable "role_description" {
  description = "Description for the deploy role."
  type        = string
  default     = null
}

variable "allowed_services" {
  description = "AWS service prefixes the stack uses (e.g. [\"lambda\", \"logs\", \"s3\"]). Each is allowed <prefix>:* on every resource in this account: the account is the service's boundary. The module's deny still applies to all of them."
  type        = list(string)

  validation {
    condition     = length(var.allowed_services) > 0 && alltrue([for s in var.allowed_services : can(regex("^[a-z0-9-]+$", s))])
    error_message = "allowed_services must be a non-empty list of AWS service prefixes, e.g. lambda or cloudwatch."
  }

  validation {
    # IAM is read plus pass_role_arns only, and the role assumes nothing:
    # allowing either here would say the opposite of the deny.
    condition     = length(setintersection(toset(var.allowed_services), toset(["iam", "sts", "organizations"]))) == 0
    error_message = "allowed_services may not name iam, sts or organizations: IAM changes are an admin apply, and the role assumes no other role."
  }
}

variable "pass_role_arns" {
  description = "Roles the deploy may pass to a service (iam:PassRole): the stack's own execution roles, e.g. its Lambdas'. No other role can be passed."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for a in var.pass_role_arns : can(regex("^arn:aws:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", a))])
    error_message = "pass_role_arns must be IAM role ARNs, with no wildcard."
  }
}

variable "max_session_duration" {
  description = "Maximum assumed-role session duration in seconds. The deploy's SDK re-assumes with a renewed token when a session ends (amber-ci#331)."
  type        = number
  default     = 3600
}

variable "oidc_provider_arn" {
  description = "ARN of this account's existing IAM OIDC provider for amber-ci.stackwell.tech. Null (the default) creates it; an account holds at most one per URL, so a second role in the account passes the first one's."
  type        = string
  default     = null
}
