# Sky Technologies — Episode 1: Production Storage, Backup & Replication on AWS and Azure

A production-ready reference architecture, built the same way on both clouds and tested by
deleting data on purpose.

| | AWS | Azure |
|---|---|---|
| Primary | S3, ca-central-1 (Montréal) | Blob, Canada Central (Toronto), ZRS in prod |
| Replica | S3, ca-west-1 (Calgary) | Blob, Canada East (Québec City) |
| Replication | CRR + Replication Time Control (15-min SLA) | Object replication (async) |
| Encryption | Customer-managed KMS keys per region, auto-rotated | Customer-managed Key Vault key, auto-rotated + infrastructure double encryption |
| Access | IAM least privilege, TLS-only bucket policy, ACLs disabled, public access blocked | Entra ID only (shared keys off), firewall default Deny, private endpoints in prod |
| Deletes on primary | Not replicated | Not replicated |
| Ransomware protection | Object Lock on replica (GOVERNANCE dev / COMPLIANCE prod) | Version-level immutability (WORM) on replica |
| Self-service restore | Versioning (30 days) | Versioning + 14-day soft delete |
| Backup tier | Old versions → Glacier at 30 days, expire at 1 year | Old versions → Archive at 30 days, expire at 1 year |
| Monitoring | Alarms on replication latency + failures → encrypted SNS → email | Availability alerts, tamper alerts (delete account/policy/vault), audit logs to Log Analytics |
| Cost control | AWS Budget (80% forecast, 100% actual) | Azure budget on the resource group |

## Layout
```
modules/aws-storage-replication     reusable AWS module
modules/azure-storage-replication   reusable Azure module
live/aws, live/azure                deployable roots (env/dev.tfvars, env/prod.tfvars)
scripts/                            up, verify, demo, down + filming: film, console, cost, record
docs/RUNBOOK.md                     what to do when an alert fires, restore procedures
../.github/workflows/ep01.yml      fmt, validate, TFLint, Checkov, ShellCheck on every PR
```

## Run it yourself

The whole lab costs very little in dev (see Cost) and builds in about 10 minutes. You run it on your own
computer, against your own AWS account and Azure subscription.

### 1. Install the tools
macOS (Homebrew):
```bash
brew install terraform awscli azure-cli jq
```
Windows: use WSL2 (Ubuntu) and install the same tools there. Linux: use your package manager.
You need Terraform 1.10 or newer.

### 2. Check your AWS account first (new accounts have traps)
- **Accounts created with AWS's new sign-up are locked to one region** (US East, Ohio, for Canada) and
  can't use opt-in regions such as Calgary. To use Montréal and Calgary: upgrade to the paid plan,
  activate **advanced features** in AWS Settings (irreversible, removes the hard spend limit), add
  `ca-central-1` and `ca-west-1` to the `RegionFloor` statement of the region-restriction SCP in
  AWS Organizations, then enable the region:
  ```bash
  aws account enable-region --region-name ca-west-1
  aws account get-region-opt-status --region-name ca-west-1   # wait for ENABLED
  ```
- In the console, gear icon → Unified Settings → **Account settings** → Visible Regions: allow the
  Canadian regions, or every console page shows "Region restricted".
- Work as an **IAM admin user**, not root. Turn on MFA. Then `aws configure` with that user's access keys
  and check with `aws sts get-caller-identity` (it should end in your user name, not `root`).
- Activate **project** as a cost-allocation tag (Billing → Cost allocation tags) so the budget filter works.

Episode 0 of the channel walks through all of this.

### 3. Check your Azure subscription
```bash
az login
az account show -o table                     # the subscription you'll deploy into
```
- A Microsoft 365 work email doesn't automatically come with an Azure subscription. If your Microsoft 365
  came through a reseller (for example GoDaddy), use a tenant you fully control.
- You need **Owner** (or Contributor + User Access Administrator) on the subscription, because the code
  creates role assignments.
- Make sure your tools use the subscription you expect. If a shell plugin sets `ARM_SUBSCRIPTION_ID`,
  set it explicitly:
  ```bash
  az account set --subscription "<name or id>"
  export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
  ```

### 4. Set your alert email
Change `alert_email` in `live/aws/env/dev.tfvars` and `live/azure/env/dev.tfvars`.
After the first build, AWS sends a **subscription confirmation** email. Click it, or alarms never arrive.

### 5. Build, check, demo, tear down
```bash
./scripts/up.sh                  # ENV=dev by default; type "yes" at each of the two plans
./scripts/verify.sh              # 15 production checks, PASS/FAIL (wait ~5 min after up for Azure roles)
PAUSE=0 ./scripts/demo.sh        # the 9 scenes: replicate, delete, attacker blocked, recover
AUTO_APPROVE=1 ./scripts/down.sh # tear down dev
```
**Teardown note:** the Azure replica is locked for 1 day in dev. If `down.sh` can't remove it the same day,
run it again the next day; everything else is already gone and the leftover costs pennies.

Production: `ENV=prod ./scripts/up.sh`, after setting up remote state (see below).

## Filming (hands-free)
One-time setup on the Mac:
```bash
brew install asciinema agg ffmpeg node
./scripts/console.sh login     # sign in to AWS + Azure once in the recording Chrome window
```
Filming day (dev): run `./scripts/console.sh login` (AWS console sessions last up to 12 hours), then
`./scripts/film.sh`. It checks both console sign-ins, builds both clouds, waits until every protection passes,
records the health check and the 9-scene demo in the terminal, and records the AWS console and Azure portal
proof shots (buckets, replicas, replication rule, Object Lock / immutability, the blocked delete, version history).
It leaves the lab running so any clip can be re-recorded; `TEARDOWN=1` also tries to tear down at the end.
`SKIP_CONSOLE=1` records terminal clips only.

Next day: `./scripts/cost.sh` records the cost reveal from the real billing data (plus console cost clips),
then `AUTO_APPROVE=1 ./scripts/down.sh` (the 1-day Azure lock has expired by then).

Output, ready for the edit: `recordings/01-up.mp4`, `02-verify.mp4`, `03-demo.mp4`, `04-down.mp4`, `cost.mp4`
and `recordings/console/<stage>-<aws|azure>.mp4` for build, replicate, protect, attack, recover and cost.
Console steps are best-effort: if a portal layout changes, that step is skipped and logged, and the clip still saves.

## Dev vs prod
| Setting | dev (filming) | prod |
|---|---|---|
| Lock / immutability | 1 day, GOVERNANCE / Unlocked | 30 days, COMPLIANCE / Unlocked → Locked after a test restore |
| Teardown | `force_destroy`, scripted unlock | Protected; `down.sh` requires typing `destroy prod` |
| Azure redundancy | LRS | ZRS primary |
| Azure private endpoints | Off (firewall + your IP) | On |
| Budget | 10 USD / 15 CAD | 50 USD / 75 CAD |

## Remote state (required for prod)
Copy `live/aws/backend.tf.example` and `live/azure/backend.tf.example` to `backend.tf`, fill in, and run
`terraform init -migrate-state`. State then lives in an encrypted, versioned, locked bucket/container, not on
a laptop. Each environment gets its own workspace (`dev`, `prod`).

## Cost (dev, torn down the same day)
Mostly fixed monthly items prorated to hours: 3 KMS keys (~$1/key/month), Key Vault key operations, Log Analytics
ingestion (MBs), RTC replication ($0.015/GB), plus a few cents of storage and requests. Real numbers from our filming run are in the episode. KMS keys and the Key Vault stay in pending deletion for their safety window after teardown.

## Known limits (honest list)
- Azure object replication metrics and **priority replication** (15-minute SLA) aren't exposed by the
  azurerm provider yet. Enable them on the replication policy in the portal (one click) for prod.
- Azure doesn't document object replication behaviour behind a storage firewall. It's covered by
  `verify.sh` and the demo. If replication stalls, see RUNBOOK.md.
- `immutability_state = "Locked"` and S3 `COMPLIANCE` mode are irreversible for the retention period.
  That's the point, but test restores in dev first.
- This is a reference baseline. Regulated workloads (PHIPA, PCI, etc.) need their own review.
