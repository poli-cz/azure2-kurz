#!/usr/bin/env python3
"""Simulace budgetu nad denními náklady: kdy který práh pošle upozornění.

Náhrada za chování budgetu v portálu, když nové předplatné ještě nemá budget nebo data. Běží bez Azure.

  python3 simulace.py
  python3 simulace.py moje-naklady.csv --budget 500

Soubor má sloupce den a naklad. Prognóza je zjednodušená (průměr posledních 7 dní do konce měsíce),
Cost Management ji počítá vlastním modelem. Jen standardní knihovna Pythonu.
"""
import argparse
import csv
import os


def cz(x):
    return f'{x:,.0f}'.replace(',', ' ')


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('csv', nargs='?', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ukazka-denni-naklady.csv'))
    ap.add_argument('--budget', type=float, default=450, help='měsíční částka (výchozí 450)')
    a = ap.parse_args()

    with open(a.csv, newline='', encoding='utf-8-sig') as f:
        dny = [(int(r['den']), float(r['naklad'])) for r in csv.DictReader(f)]
    if not dny:
        raise SystemExit('Soubor neobsahuje žádné dny.')

    prahy = [('Actual', 50), ('Forecasted', 100), ('Actual', 100)]
    celkem, hotovo, okno = 0.0, set(), []
    print(f'Budget {cz(a.budget)} na měsíc, prahy Actual 50 %, Actual 100 %, Forecasted 100 %')
    print(f'{"Den":>3}{"utraceno":>10}{"prognóza":>10}  upozornění')
    for den, naklad in dny:
        celkem += naklad
        okno = (okno + [naklad])[-7:]
        prognoza = celkem + sum(okno) / len(okno) * (len(dny) - den)
        for typ, procento in prahy:
            hodnota = celkem if typ == 'Actual' else prognoza
            if (typ, procento) not in hotovo and hodnota >= a.budget * procento / 100:
                hotovo.add((typ, procento))
                print(f'{den:>3}{cz(celkem):>10}{cz(prognoza):>10}  {typ} {procento} %')
    print(f'Konec měsíce: utraceno {cz(celkem)}, tedy {100 * celkem / a.budget:.0f} % budgetu. Budget nic nezastavil.')


if __name__ == '__main__':
    main()
