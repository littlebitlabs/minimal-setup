load("customer_tiers", "tier_for_spend", "label", "upgrade_needed")

def min_main():
    spend = float(input["spend"])
    tier = tier_for_spend(spend)
    return {"name": input["name"], "tier": tier, "label": label(input["name"], tier), "upgrade_needed": upgrade_needed(input["current_tier"], spend)}
