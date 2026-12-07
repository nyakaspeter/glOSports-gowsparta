# Per-frame host time of a bench CSV from frame <first> on (default 1700, the
# level is up and the input running): host frame ms, GE list ms, the rest.
#   python3 -I frame-stats.py <csv> [first]
import csv, statistics as st, sys
first = int(sys.argv[2]) if len(sys.argv) > 2 else 1700
r = [x for x in csv.DictReader(open(sys.argv[1])) if int(x['frame']) >= first]
def show(name, v):
    v = sorted(v)
    print(f"{name:14s} avg {st.mean(v):6.2f}  p50 {v[len(v)//2]:6.2f}  p90 {v[int(len(v)*.9)]:6.2f}  p99 {v[int(len(v)*.99)]:6.2f}  max {v[-1]:6.2f}")
ft = [float(x['host_frame_ms']) for x in r]; ge = [float(x['ge_ms']) for x in r]
print(f"{len(r)} frames from {first}")
show('frame ms', ft); show('ge ms', ge); show('frame - ge', [a - b for a, b in zip(ft, ge)])
