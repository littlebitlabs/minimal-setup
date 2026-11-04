"""order_stats: summaries over a list of order dicts {id, customer_id, status, total}."""

def count_by_status(orders):
    counts = {}
    for o in orders:
        counts[o["status"]] = counts.get(o["status"], 0) + 1
    return counts

def revenue(orders, statuses = ["delivered", "shipped"]):
    total = 0.0
    for o in orders:
        if o["status"] in statuses:
            total += float(o["total"])
    return total

def top_customers(orders, n = 3):
    spend = {}
    for o in orders:
        if o["status"] != "cancelled":
            cid = int(o["customer_id"])
            spend[cid] = spend.get(cid, 0.0) + float(o["total"])
    pairs = sorted([(amount, cid) for cid, amount in spend.items()], reverse = True)
    return [{"customer_id": cid, "spend": amount} for amount, cid in pairs][:n]
