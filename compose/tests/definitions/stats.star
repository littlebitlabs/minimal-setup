load("order_stats", "count_by_status", "revenue", "top_customers")

def min_main():
    orders = input["orders"]
    return {"by_status": count_by_status(orders), "revenue": revenue(orders), "top_customers": top_customers(orders, 3)}
