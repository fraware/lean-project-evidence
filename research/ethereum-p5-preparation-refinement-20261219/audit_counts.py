from group_tests import corpus

def audit(xs, fault):
    index = {}
    for i, key in enumerate(xs):
        if key == (1 if fault == "zero" else 0):
            continue
        index.setdefault(key, []).append(i + (fault == "offset"))
    if fault == "prepend":
        for v in index.values():
            v.reverse()
    entries = sorted(index.items(), reverse=fault == "descending")
    ordered = entries[::-1] if fault == "ties" else entries
    return entries, sorted(ordered, key=lambda x:len(x[1]))

for fault in ['original','ties','zero','offset','prepend','descending']:
    counts = [0,0]
    for xs in corpus():
        for j,(one,two) in enumerate(zip(audit(xs,None),audit(xs,fault),strict=True)):
            counts[j]+= one!=two
    print(fault,*counts)
