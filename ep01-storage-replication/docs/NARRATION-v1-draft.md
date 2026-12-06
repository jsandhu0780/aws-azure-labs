# Episode 1 — "I tried to destroy my backups on AWS and Azure. Here's what happened."

Target: 10–12 min. Scene numbers match `scripts/demo.sh`.

**Hook (0:00 — Higgsfield b-roll: dark server room, a file shattering)**
"Ransomware doesn't just encrypt your files. It goes after your backups first. Today I'm building a production backup setup on AWS and Azure, then attacking it: deleting the data, and trying to wipe the backups too. Let's see what survives. And I'll show you exactly what it cost."

**Architecture (0:30 — animated diagram)**
"Same design on both clouds. Primary storage in one Canadian region, an automatic copy in another. Every change is versioned. The copy is locked: write once, nobody can delete it until the retention period ends. Everything is encrypted with keys we control, and if anything goes wrong, I get an alert."

**What makes it production (1:30 — quick cuts of the code, highlight lines)**
"This isn't a tutorial bucket. No public access, no shared passwords, Azure accepts only signed-in identities. Encryption keys rotate automatically. Every change goes through a security scan, 139 checks, zero failures. All the code is free on GitHub."

**Build + verify (3:00 — up.sh, then verify.sh with PASS lines)**
"One command builds both clouds. A second one proves every protection is actually on."

**Scenes 1–3: replicate (4:00)**
"Upload a customer file to both clouds... and the race is on." → Call out both times. AWS has a 15-minute guarantee; Azure is best-effort.

**Scenes 4–6: accidental delete (5:30)**
"Someone deletes it. The primary is empty on both clouds. The replicas? Still there. Deletes are never copied over. One setting, and it's the difference between a backup and a mirror that deletes your backup too."

**Scene 7: the ransomware test (7:00 — slow down, the money shot)**
"Now I'm the attacker, with full access to the account. Delete the backup itself... AWS: access denied, Object Lock. Azure: blocked, immutability policy. In production this is compliance mode. Not even the account owner can delete it for 30 days."

**Scenes 8–9: recover (8:30)**
"Versioning means nothing was really lost. One command on AWS, two on Azure, and the file is back."

**Verdict + cost (9:30 — cost screenshots)**
"AWS: guaranteed replication, simpler recovery. Azure: stronger identity lockdown out of the box. Cost for this whole session: [$]. And `down.sh` cleans everything up."

**CTA (10:30)**
"Next episode: backing up and restoring real servers and databases. If you want this running for your business, Sky Technologies sets it up. Link below."
