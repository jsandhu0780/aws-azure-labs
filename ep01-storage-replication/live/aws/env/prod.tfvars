# Production: COMPLIANCE mode means nobody (not even root) can delete a version for 30 days.
env                = "prod"
alert_email        = "support@skytechnologies.ca"
object_lock_mode   = "COMPLIANCE"
object_lock_days   = 30
force_destroy      = false
monthly_budget_usd = 50
