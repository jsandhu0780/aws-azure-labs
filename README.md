# AWS + Azure Labs by Sky Technologies

Production-grade cloud builds on **AWS and Azure, side by side**. Every episode builds a real setup,
breaks it on purpose, recovers it, and shows what it actually cost. All the code is here, free to use.

Companion code for the **Sky Technologies** YouTube channel.

## Episodes

| # | Episode | Folder | What you get |
|---|---|---|---|
| 0 | Before you build: the setup traps that cost me hours | [`ep00-account-setup`](ep00-account-setup) | Checklist for new AWS and Azure accounts |
| 1 | I tried to destroy my backups on AWS and Azure | [`ep01-storage-replication`](ep01-storage-replication) | Encrypted storage replicated to a second Canadian region, locked against deletion, with alerts and budgets |
| 2 | Backup and restore of servers and databases | coming soon | |

## How each episode is built

- **Terraform** for both clouds, with separate dev and production settings.
- **Scripts** to build, verify, demo and tear down: `up.sh`, `verify.sh`, `demo.sh`, `down.sh`.
- **CI on every change:** formatting, validation, TFLint, a Checkov security scan and ShellCheck.
- **An honest "known limits" list** in each episode's README.

Start with the episode's own README. If your AWS account is new, read [Episode 0](ep00-account-setup) first.

## Costs and safety

These labs create real cloud resources in **your** accounts, and you pay for them. Dev settings are chosen
to be cheap and easy to tear down, and each episode shows the real cost from our own run. Always run
the episode's `down.sh` when you're done.

Production settings (for example S3 Object Lock in COMPLIANCE mode, or a locked Azure immutability policy)
are intentionally impossible to undo before the retention period ends. Read the README before using them.

## Licence

[MIT](LICENSE). Use it, change it, ship it. No warranty.

Want this running for your business? [Sky Technologies](https://skytechnologies.ca) sets it up.
