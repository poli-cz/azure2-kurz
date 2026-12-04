#!/usr/bin/env python3
"""Showback z exportu Cost Management ve formátu FOCUS (CSV, rozbalený).

Sečte EffectiveCost (amortizované náklady) podle tagu, nepřiřazené náklady ukáže zvlášť
a náklady platformy (CC-PLATFORM) rozpočítá na týmy poměrem k jejich přímým nákladům.

  python3 showback.py sample-focus.csv
  python3 showback.py part_0_0001.csv --tag CostCenter --platform CC-PLATFORM

Jen standardní knihovna Pythonu, běží v Cloud Shellu bez instalace balíčků.
"""
import argparse
import csv
import json
from collections import defaultdict


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('csv', help='soubor exportu FOCUS (CSV)')
    ap.add_argument('--tag', default='CostCenter', help='tag pro alokaci (výchozí CostCenter)')
    ap.add_argument('--platform', default='CC-PLATFORM', help='hodnota tagu sdílených nákladů platformy')
    a = ap.parse_args()

    by_tag, list_cost, effective = defaultdict(float), 0.0, 0.0
    currency = ''
    with open(a.csv, newline='', encoding='utf-8-sig') as f:
        for r in csv.DictReader(f):
            cost = float(r.get('EffectiveCost') or 0)
            list_cost += float(r.get('ListCost') or 0)
            effective += cost
            currency = r.get('BillingCurrency') or currency
            try:
                tags = json.loads(r.get('Tags') or '{}')
            except json.JSONDecodeError:
                tags = {}
            by_tag[tags.get(a.tag, '(bez tagu)')] += cost

    shared = by_tag.pop(a.platform, 0.0)
    untagged = by_tag.pop('(bez tagu)', 0.0)
    direct = sum(by_tag.values())
    print(f'Showback podle tagu {a.tag} ({currency})')
    print(f'{"Středisko":<14}{"přímé":>12}{"podíl platformy":>18}{"celkem":>12}')
    for k, v in sorted(by_tag.items(), key=lambda x: -x[1]):
        part = shared * v / direct if direct else 0.0
        print(f'{k:<14}{v:>12.2f}{part:>18.2f}{v + part:>12.2f}')
    print(f'{"(bez tagu)":<14}{untagged:>12.2f}{"":>18}{untagged:>12.2f}')
    total = direct + shared + untagged
    print(f'\nPodíl nákladů s tagem {a.tag}: {100 * (total - untagged) / total:.1f} %' if total else '')
    if list_cost:
        print(f'Effective Savings Rate: {100 * (list_cost - effective) / list_cost:.1f} % (úspora oproti ceníkové ceně)')


if __name__ == '__main__':
    main()
