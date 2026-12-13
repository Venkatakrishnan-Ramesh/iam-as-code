# iam-as-code

[![ci](https://github.com/Venkatakrishnan-Ramesh/iam-as-code/actions/workflows/ci.yml/badge.svg)](https://github.com/Venkatakrishnan-Ramesh/iam-as-code/actions/workflows/ci.yml) · [Learning guide](https://venkatakrishnan-ramesh.github.io/iam-as-code/)

Terraform modules for least-privilege IAM on **AWS** and **GCP**, with the guardrails enforced by
tests and CI instead of code review alone.

- **AWS**: roles with exact-action policies, GitHub Actions OIDC trust pinned to a repo and ref,
  permissions boundaries that block privilege escalation.
- **GCP**: service accounts that refuse primitive and escalation roles, and Workload Identity
  Federation for GitHub Actions pinned to an owner, exact repositories and optional refs.
- **No long-lived credentials**: no IAM access keys, no service account keys. Humans impersonate,
  CI federates.
- **Runs without paid accounts**: every check below runs offline against mocked or fake-credential
  plans. No AWS account or GCP project is needed to run the test suite.

> Status: tested with `terraform test` (mock providers) and offline plans. These modules have not
> been applied to a real AWS account or GCP project by this repo's CI. Review and apply in a
> sandbox first.

## Modules

| Module | What it creates | Refuses |
|---|---|---|
| [`aws/least-privilege-role`](modules/aws/least-privilege-role) | Role, managed policy, attachment. Trust via named AWS principals, service principals, or GitHub OIDC. | wildcard actions (`*`, `s3:Get*`), bare `*` resources, `*` principals, account-root trust, wildcard OIDC `sub` |
| [`aws/permissions-boundary`](modules/aws/permissions-boundary) | Boundary policy: allow ceiling, deny IAM privilege escalation and boundary removal, optional region lock. | wildcard ceiling actions, bare `*` resources |
| [`aws/github-oidc-provider`](modules/aws/github-oidc-provider) | The GitHub Actions OIDC provider (audience `sts.amazonaws.com`). | n/a |
| [`gcp/service-account`](modules/gcp/service-account) | Service account, project role bindings (optionally IAM-conditioned), impersonation grants. | `roles/owner\|editor\|viewer`, escalation roles (`securityAdmin`, `serviceAccountTokenCreator` project-wide, ...), `allUsers`, SA keys |
| [`gcp/workload-identity-github`](modules/gcp/workload-identity-github) | Pool, GitHub provider with an attribute condition, per-repo `workloadIdentityUser` bindings. | wildcard repos or refs, repos outside `github_owner` |

## Example

```hcl
module "ci_deployer" {
  source = "./modules/aws/least-privilege-role"
  name   = "example-ci-deployer"

  github_oidc = {
    provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    subjects     = ["repo:example-org/example-app:ref:refs/heads/main"]
  }

  statements = [{
    sid       = "WriteArtifacts"
    actions   = ["s3:PutObject", "s3:GetObject"]
    resources = ["arn:aws:s3:::example-artifacts/builds/*"]
  }]
}
```

Full compositions: [`examples/aws`](examples/aws) and [`examples/gcp`](examples/gcp).

## Checks

| Check | Command | Where it runs |
|---|---|---|
| Format | `terraform fmt -check -recursive` (`make fmt`) | CI `fmt` |
| Validate | `terraform validate` on every module and example (`make validate`) | CI `validate` |
| Lint | `tflint` with the terraform, aws and google rulesets (`make lint`) | CI `lint` |
| Security scan | `checkov` over modules and examples (`make scan`) | CI `security-scan` |
| Plan assertions | `terraform test` per module, mock providers (`make test`) | CI `test` |
| Policy as code | `policy/check_plan.py` on offline plan JSON, plus a deliberately bad fixture that must be rejected (`make policy`) | CI `policy` |
| Drift | `terraform plan -detailed-exitcode` on a schedule ([`drift.yml`](.github/workflows/drift.yml)) | opt-in, needs real state |

`make ci` runs everything except drift. Requirements: Terraform >= 1.7 (CI pins 1.17.3), tflint,
checkov, Python 3.

### Two layers on purpose

1. **Variable validation** stops a bad input at plan time inside the module.
2. **`policy/check_plan.py`** inspects the final plan JSON of any root module, including ones that
   build IAM without these modules. Rules `IAM-000` to `IAM-009` are listed in the script header.
   It fails closed: a policy not known at plan time is a violation (`IAM-000`).

`policy/fixtures/bad` is intentionally insecure and is planned, never applied. `scripts/policy-gate.sh`
fails if the gate does not reject it or if any rule stops firing, so the rules cannot silently rot.

### Drift check

`scripts/drift-check.sh <dir>` exits `0` in sync, `2` drift, `1` error. The scheduled workflow is off
until you set `DRIFT_ENABLED=true` and the variables described in `drift.yml`. Give it a read-only
role. Drift detection is only meaningful with real state, so CI does not run it by default.

## Threat model

**Assets**: the cloud accounts and projects these roles live in; the CI pipeline that deploys to them.

**Adversaries**: (1) a compromised or malicious dependency or workflow in a repo that has a CI role,
(2) a fork or an unrelated repo trying to mint credentials, (3) a leaked long-lived key,
(4) an over-permissioned teammate or role escalating its own privileges, (5) an honest mistake in code
review (a stray `*`).

| Threat | Control | Enforced by |
|---|---|---|
| Any GitHub repo assumes the CI role | OIDC `sub` must be an exact repo and ref or environment; wildcards rejected; `aud` pinned to `sts.amazonaws.com`. GCP provider pins owner and exact repo list. | validation, `terraform test`, `IAM-006` |
| Role grants far more than it needs | Fully qualified actions only, scoped resources, optional IAM conditions | validation, `IAM-001`, `IAM-002`, `IAM-003` |
| Anyone can assume the role | Named role or user ARNs only; no `*`, no account root; optional MFA and external ID | validation, `IAM-004`, `IAM-005` |
| Role escalates to admin | Permissions boundary denies policy attach or put, role create, boundary removal; GCP escalation roles refused | boundary tests, validation, `IAM-007` |
| Long-lived key leaks | Modules create none; plans containing keys fail | `IAM-009` |
| Public exposure on GCP | `allUsers` and `allAuthenticatedUsers` refused | validation, `IAM-008` |
| Out-of-band change weakens a role | Scheduled drift plan | `drift-check.sh` |
| Unreviewed CI or tooling supply chain | Pinned Terraform and checkov versions, Dependabot for actions and providers | `ci.yml`, `dependabot.yml` |

**Out of scope**: Terraform state security (use an encrypted remote backend with access control),
organisation-level controls (SCPs, org policy), the data-plane permissions of services themselves,
and anything that needs a live account to verify. A boundary and these rules limit blast radius; they
do not make a compromised CI runner safe.

**Residual risks**: a role is only as tight as the resources you list; `repo:owner/repo:pull_request`
subjects let any PR workflow in that repo assume the role, so use them only for read-only roles;
the GCP escalation-role list is a denylist and will not cover every dangerous role.

## Learn it

**[Read the guide: venkatakrishnan-ramesh.github.io/iam-as-code](https://venkatakrishnan-ramesh.github.io/iam-as-code/)**. The walkthrough source lives in [`docs/`](docs) and is published with GitHub Pages: IAM concepts, every module explained line by line, how the tests and the policy gate work, mistakes made while building, and hands-on exercises. Rebuild it with `make docs`; CI fails if it is stale.

## Layout

```
modules/aws/*  modules/gcp/*   reusable modules, each with tests/*.tftest.hcl
examples/aws   examples/gcp    root modules used by validate, lint, scan and the policy gate
policy/        check_plan.py, unit tests, bad fixture
scripts/       plan-json.sh, policy-gate.sh, drift-check.sh
.github/       ci.yml, drift.yml, dependabot.yml
docs/          learning guide (template.html + build.py -> index.html)
```

## License

MIT
