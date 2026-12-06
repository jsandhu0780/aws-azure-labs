# Episode 1: "I tried to destroy my backups on AWS and Azure. Here's what happened."

Target: about 11 minutes. About 1,050 words of voiceover (about 7.5 min at a natural pace); the demo footage carries the rest without narration.
Footage names refer to `recordings/`. Real numbers from the filming run on Dec 5, 2026.
Fill in after `./scripts/cost.sh`: **[AWS_COST]**, **[AZURE_COST]**, **[TOTAL_COST]**, **[HOURS]**.
Record the cost section (Part 9) as its own voiceover clip, so the rest can be voiced now.

---

## 1. Hook (0:00 to 0:35)
*Footage: broll/01-servers-dark, broll/03-files-deleted, broll/02-attacker, then terminal 03-demo scene 7 (the two "blocked" lines).*

Your files are gone. One bad click, one stolen password, one bad day.

And here's the part most people don't know: modern ransomware doesn't just encrypt your files. It goes after your backups first. Because if the backups are gone, you pay.

So today I'm building a real, production-grade backup setup on AWS and on Azure, side by side. Then I'm going to try to destroy it. I'll delete the data. Then I'll become the attacker and try to wipe the backups too.

Let's see what survives. And at the end, I'll show you exactly what this cost, down to the cent.

## 2. Intro (0:35 to 0:45)
*Footage: broll/07-logo-sting, "Sky Technologies" title overlay.*

This is Sky Technologies. Every episode, I build a real cloud setup, break it on purpose, and show you what it costs. All the code is free on GitHub.

## 3. The design (0:45 to 2:00)
*Footage: Canada map animation (Montreal to Calgary, Toronto to Quebec), then console/build-aws and console/build-azure.*

Here's the plan. Same design on both clouds.

On AWS, the main storage lives in Montreal, and every file is automatically copied to Calgary. On Azure, the main storage is in Toronto, and the copy goes to Quebec City. Four locations, all in Canada. If your business has to keep data in the country, this checks that box.

Every change is versioned, so an old copy of every file is kept. The copy in the second city is locked: it can be written once, and nobody can delete it until the lock expires. Not an employee, not an admin, and not an attacker with stolen passwords.

Everything is encrypted with keys we control, not the cloud's default keys. And if replication fails, or someone tries to delete something important, I get an email.

## 4. What makes it production (2:00 to 3:15)
*Footage: quick cuts of the Terraform code with highlighted lines; console/protect-aws and console/protect-azure.*

Now, this isn't a tutorial bucket you click together in five minutes.

There's no public access, anywhere. On Azure, the storage access keys are switched off completely, so only signed-in identities get in. The storage firewall blocks everything except my own address. Encryption keys rotate on their own. There's a budget with alerts on both clouds, so a mistake can't quietly run up a bill.

The whole thing is written as code with Terraform, and every change goes through a security scanner: 139 checks, zero failures. Dev and production are separate, with stricter settings in production. I'll come back to that, because it matters a lot.

## 5. Build and verify (3:15 to 4:15)
*Footage: terminal 01-up (speed up the long parts), then 02-verify with all the PASS lines.*

One command builds both clouds. On AWS that's 29 resources, on Azure 30.

But "it deployed" doesn't mean "it's protected." So a second script checks every protection is actually switched on: versioning, encryption, the lock, replication, the firewall, alerts. Fifteen checks. Fifteen passes.

Now let's break it.

## 6. The race: replication (4:15 to 5:30)
*Footage: terminal 03-demo scenes 1 to 3; console/replicate-aws and console/replicate-azure; map animation again with the timings.*

I'm creating an important file: customer records. I upload it to the main storage on both clouds at the same moment. Now we wait for it to show up in the second city.

AWS: 21 seconds, and it's in Calgary.

Azure: 135 seconds, and it's in Quebec.

That gap is a real difference. On AWS I turned on Replication Time Control, which is designed to copy 99.99 percent of new files within 15 minutes, and it's backed by an SLA. Standard Azure object replication has no guaranteed time. Azure does sell an optional priority replication with its own 15-minute SLA; I didn't turn it on here, so this is the default experience. For most small businesses, two minutes is fine. If every minute of data counts for you, that guarantee is worth paying for on either cloud.

## 7. Disaster: the accidental delete (5:30 to 6:45)
*Footage: terminal 03-demo scenes 4 to 6; broll/03-files-deleted as a cutaway.*

Now the disaster. Someone deletes the file from the main storage. Maybe a mistake, maybe a bad script.

The main storage is empty, on both clouds.

But the copies? Still there. In Calgary, and in Quebec.

This is the most important setting in the whole build, and a lot of setups get it wrong: deletes are not copied. If your second copy faithfully mirrors every change, including deletes, it isn't a backup. It's a second place to lose your data.

## 8. The ransomware test (6:45 to 8:45)
*Footage: broll/02-attacker, then terminal 03-demo scene 7 slowed down; hold on the two "blocked" lines. Then console/attack-aws (the "Successfully deleted" screen) for the Governance point.*

Now I'm the attacker. I have full access to the account. I'm going straight for the backups.

Delete the locked copy on AWS.

Access denied. The object is protected by Object Lock.

Delete the locked copy on Azure.

Not permitted. The file is immutable because of a policy.

Both clouds said no. The data I need to recover is still there.

Now, I want to be completely honest about one thing, because a lot of videos skip it. Watch what happens when I try the same delete as an administrator in the AWS console.

It worked. The console deleted it.

That's because this test environment uses Governance mode, which lets an admin with special permission override the lock. I did that on purpose, so I can tear the lab down. In production, this project uses Compliance mode for 30 days. In Compliance mode, nobody can delete it. Not me, not an attacker, not even the root account of the AWS account. On Azure, production gets the same treatment: once a test restore has worked, the policy is locked, and a locked policy can't be removed by anyone.

So if you take one thing from this video: check which mode your backups are in.

## 9. Recovery (8:45 to 9:30)
*Footage: terminal 03-demo scenes 8 and 9; console/recover-aws and console/recover-azure.*

Time to recover. Because everything is versioned, nothing was really lost.

On AWS it's one command: remove the delete marker, and the file is back. On Azure, it's two: download the previous version and put it back.

Back on both clouds. Total downtime: as long as it takes you to run a command.

## 10. The cost (9:30 to 10:15)
*Record this part separately after `cost.sh`. Footage: console/cost-aws, console/cost-azure.*

So what did all this cost?

This lab ran for about [HOURS] hours. AWS: [AWS_COST]. Azure: [AZURE_COST]. Total: [TOTAL_COST].

[Confirm after cost.sh, then keep or rewrite: Most of that is the encryption keys, which are billed by the month whether you store one file or a million. The storage itself, for a real small business, is usually a few dollars a month.] And when I'm done, one script tears it all down.

## 11. Verdict (10:15 to 10:45)
*Footage: split screen, AWS on the left, Azure on the right.*

So, AWS or Azure?

AWS wins on speed and a replication guarantee, and recovery is a single command. Azure wins on locking down identity out of the box, with access keys switched off entirely. Both blocked the attacker. Both protected the data.

Honestly, pick the one your business already uses, and set it up like this.

## 12. Call to action (10:45 to 11:10)
*Footage: broll/08-end-card with end-screen elements.*

All the code is free on GitHub, link below. If you just opened a new AWS account, watch my setup episode first, because there are a couple of traps that cost me hours.

Next episode: backing up and restoring real servers and databases.

And if you want this running for your business, without spending your weekend on it, Sky Technologies sets it up. Link in the description.
