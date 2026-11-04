"""customer_tiers: the tier a lifetime spend earns, and the label shown to staff."""

THRESHOLDS = [("gold", 1000.0), ("silver", 250.0)]

def tier_for_spend(spend):
    for name, minimum in THRESHOLDS:
        if spend >= minimum:
            return name
    return "bronze"

def label(name, tier):
    return "%s (%s)" % (name, tier)

def upgrade_needed(current_tier, spend):
    return tier_for_spend(spend) != current_tier
