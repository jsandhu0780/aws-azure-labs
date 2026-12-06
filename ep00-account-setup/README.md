# Episode 0: Before you build on AWS or Azure

The traps that cost me hours when I set up new accounts for this channel, and how to get past them.
Do this once, before running any episode.

![Checklist](checklist.png)

## AWS

1. **Know your sign-up type.** Accounts created with AWS's new sign-up are "projects" locked to one home
   region (US East, Ohio, for Canada), and opt-in regions such as Calgary aren't available. Upgrading to the
   paid plan doesn't change that.
2. **Need other regions?** In AWS Settings → Projects → Actions → *Explore advanced features*, activate
   advanced features. It **can't be undone**, and it **removes the hard spend limit** (use budgets instead).
3. **Edit the region policy.** In AWS Organizations → Policies → Service control policies, open the region
   restriction policy and add your regions to the `RegionFloor` statement, for example:
   ```json
   "aws:RequestedRegion": ["unspecified", "us-east-1", "us-east-2", "us-west-2", "ca-central-1", "ca-west-1"]
   ```
   Then enable the opt-in region and wait for `ENABLED`:
   ```bash
   aws account enable-region --region-name ca-west-1
   aws account get-region-opt-status --region-name ca-west-1
   ```
4. **Console: Visible Regions.** Gear icon → Unified Settings → *Account settings* → Visible Regions.
   Otherwise every page in those regions shows "Region restricted".
5. **Work as an IAM admin, not root.** Create an admin user, enable console access and MFA, and use its
   access keys for the CLI. Check with `aws sts get-caller-identity`.
6. **Skip the support upsell** unless you need it: the free trial turns into a paid monthly plan.

## Azure

1. **A work email isn't an Azure subscription.** `az login` may say *No subscriptions found*.
2. **Reseller-managed Microsoft 365 tenant (for example GoDaddy)?** You don't get full admin rights there.
   Use a tenant you fully control.
3. **Check you're Owner** on the subscription (Terraform creates role assignments):
   ```bash
   az role assignment list --assignee "$(az ad signed-in-user show --query id -o tsv)" \
     --scope "/subscriptions/$(az account show --query id -o tsv)" -o table
   ```
4. **Check which subscription your tools use.** A shell plugin can set `ARM_SUBSCRIPTION_ID` silently:
   ```bash
   az account set --subscription "<name or id>"
   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
   ```

## Both clouds

- **Budgets with email alerts** on both clouds.
- **Confirm the alert emails.** AWS sends a subscription confirmation first; until you click it, no alarms arrive.
