import bridge
import money
from test_money_cash import save
b=save((100,200), stats=[(money.STAT_CASH,1,100),(money.STAT_CASH_PLUS_CHECKING,1,100),(money.STAT_CASH,2,200),(money.STAT_CASH_PLUS_CHECKING,2,200)])
row=next(x for x in bridge.editable(b) if x["kind"]=="cash" and x["inv"]==0)
edited,log=bridge.apply_bytes(b,[dict(inv=row["inv"],idx=row["idx"],newValue=500)])
assert next(x["value"] for x in bridge.editable(edited) if x["kind"]=="cash" and x["inv"]==0)==500
assert next(x["value"] for x in bridge.editable(b) if x["kind"]=="cash" and x["inv"]==0)==100
try: bridge.apply_bytes(b,[dict(inv=row["inv"],idx=row["idx"],newValue=row["max"]+1)])
except ValueError: pass
else: raise AssertionError("invalid balance accepted")
print("Offline bridge smoke test passed")
