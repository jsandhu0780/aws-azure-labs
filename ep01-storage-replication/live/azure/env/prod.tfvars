# Production. Lock immutability only after a successful test restore: "Locked" is irreversible.
env                      = "prod"
alert_email              = "support@skytechnologies.ca"
primary_redundancy       = "ZRS"
immutability_days        = 30
immutability_state       = "Unlocked"
enable_private_endpoints = true
grant_break_glass_owner  = false
monthly_budget_cad       = 75
