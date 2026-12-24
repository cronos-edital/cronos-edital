"""Gera vetores de referência do py-fsrs para test/fixtures/fsrs_vectors.json."""
import json, random, sys
from datetime import datetime, timedelta, timezone
from fsrs import Scheduler, Card, Rating
import fsrs

random.seed(42)
base = datetime(2026, 1, 5, 12, 0, tzinfo=timezone.utc)
cases = []

def run(name, ratings_offsets, **kw):
    sch = Scheduler(enable_fuzzing=False, **kw)
    card = Card(due=base)
    steps = []
    for rating, offset_min in ratings_offsets:
        when = base + timedelta(minutes=offset_min)
        card, _ = sch.review_card(card, Rating(rating), when)
        steps.append({
            "rating": rating,
            "when": when.isoformat().replace("+00:00", "Z"),
            "state": int(card.state),
            "step": card.step,
            "stability": card.stability,
            "difficulty": card.difficulty,
            "due": card.due.isoformat().replace("+00:00", "Z"),
            "retrievability_at_due": sch.get_card_retrievability(card, card.due),
        })
    cases.append({"name": name, "config": {k: v for k, v in kw.items()}, "steps": steps})

# Sequências fixas
run("good_seq", [(3, 0), (3, 10), (3, 60*24*2), (3, 60*24*12), (3, 60*24*40)])
run("easy_first", [(4, 0), (3, 60*24*15), (4, 60*24*80)])
run("again_lapse", [(3, 0), (3, 10), (3, 60*24*3), (1, 60*24*20), (3, 60*24*20 + 10), (2, 60*24*30)])
run("hard_steps", [(2, 0), (2, 5), (3, 20), (2, 60*24*2), (1, 60*24*5), (4, 60*24*5+15)])
run("retention_80", [(3, 0), (3, 10), (3, 60*24*3), (3, 60*24*15)], desired_retention=0.8)
run("retention_95_max30", [(3, 0), (3, 10), (4, 60*24*3), (4, 60*24*40)], desired_retention=0.95, maximum_interval=30)

# Sequências aleatórias
for i in range(20):
    t = 0
    seq = []
    for _ in range(random.randint(3, 12)):
        r = random.choices([1, 2, 3, 4], weights=[2, 2, 6, 1])[0]
        seq.append((r, t))
        t += random.choice([1, 5, 10, 60, 60*20, 60*24, 60*24*3, 60*24*9, 60*24*30, 60*24*100])
    kw = {}
    if i % 3 == 1:
        kw["desired_retention"] = round(random.uniform(0.75, 0.97), 3)
    run(f"random_{i}", seq, **kw)

json.dump({"source": f"py-fsrs {fsrs.__version__ if hasattr(fsrs,'__version__') else '6.3.4'}", "base": base.isoformat().replace("+00:00","Z"), "cases": cases}, open(sys.argv[1], "w"), indent=1)
print(len(cases))
