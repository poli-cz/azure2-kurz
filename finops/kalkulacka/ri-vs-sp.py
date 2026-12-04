#!/usr/bin/env python3
"""Kalkulačka cenových modelů VM z veřejného Azure Retail Prices API (bez přihlášení).

Pro zadanou velikost VM a region vypíše měsíční cenu pay-as-you-go, Savings Plan 1 a 3 roky,
rezervace 1 a 3 roky a Spot, slevu oproti PAYG a bod zvratu rezervace (podíl hodin, kdy musí VM běžet).

  python3 ri-vs-sp.py Standard_D4s_v5
  python3 ri-vs-sp.py Standard_E8s_v5 --region northeurope --hours 264 --count 6

Ceny jsou maloobchodní v USD; vaše smlouva (EA, MCA) může mít jiné. Jen standardní knihovna Pythonu.
"""
import argparse
import json
import time
import urllib.error
import urllib.parse
import urllib.request

API = 'https://prices.azure.com/api/retail/prices'
HOURS_PER_MONTH = 730  # Azure počítá měsíc jako 730 hodin


def fetch(sku, region):
    flt = (f"serviceName eq 'Virtual Machines' and armRegionName eq '{region}' "
           f"and armSkuName eq '{sku}'")
    url = API + '?' + urllib.parse.urlencode({'api-version': '2023-01-01-preview', '$filter': flt})
    items = []
    while url:
        for attempt in range(6):
            try:
                with urllib.request.urlopen(url, timeout=30) as r:
                    data = json.load(r)
                break
            except urllib.error.HTTPError as e:
                if e.code != 429:
                    raise
                time.sleep(5 * (attempt + 1))  # API omezuje počet dotazů
        else:
            raise SystemExit('Retail Prices API stále vrací 429, zkuste to za chvíli.')
        items += data.get('Items', [])
        url = data.get('NextPageLink')
    return items


def cz(x, d=2):
    """Číslo česky: desetinná čárka, mezera v tisících."""
    return f'{x:,.{d}f}'.replace(',', ' ').replace('.', ',')


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('sku', help='armSkuName, například Standard_D4s_v5')
    ap.add_argument('--region', default='westeurope')
    ap.add_argument('--hours', type=float, default=HOURS_PER_MONTH, help='hodin běhu za měsíc (výchozí 730)')
    ap.add_argument('--count', type=int, default=1, help='počet VM')
    a = ap.parse_args()

    payg = spot = ri1 = ri3 = sp1 = sp3 = None
    for i in fetch(a.sku, a.region):
        prod, meter = i['productName'], i['meterName']
        if 'Windows' in prod or 'Low Priority' in meter:
            continue  # jen Linux (licence Windows se platí zvlášť)
        if i['type'] == 'Consumption' and 'Spot' in meter:
            spot = i['retailPrice']
        elif i['type'] == 'Consumption':
            payg = i['retailPrice']
            for s in i.get('savingsPlan', []):
                if s['term'] == '1 Year':
                    sp1 = s['retailPrice']
                elif s['term'] == '3 Years':
                    sp3 = s['retailPrice']
        elif i['type'] == 'Reservation':
            if i.get('reservationTerm') == '1 Year':
                ri1 = i['retailPrice'] / 12
            elif i.get('reservationTerm') == '3 Years':
                ri3 = i['retailPrice'] / 36
    if payg is None:
        raise SystemExit(f'Pro {a.sku} v {a.region} nebyla nalezena cena pay-as-you-go.')

    n, h = a.count, a.hours
    rows = [('Pay-as-you-go', payg * h * n),
            ('Savings Plan 1 rok', sp1 * HOURS_PER_MONTH * n if sp1 else None),
            ('Savings Plan 3 roky', sp3 * HOURS_PER_MONTH * n if sp3 else None),
            ('Rezervace 1 rok', ri1 * n if ri1 else None),
            ('Rezervace 3 roky', ri3 * n if ri3 else None),
            ('Spot', spot * h * n if spot else None)]
    base = payg * HOURS_PER_MONTH * n
    print(f'{a.sku}, {a.region}, Linux, {n}× VM, {h:g} h za měsíc (USD, maloobchodní ceny)')
    print(f'{"Model":<22}{"za měsíc":>12}{"sleva vůči PAYG 24×7":>24}')
    for name, cost in rows:
        if cost is None:
            print(f'{name:<22}{"–":>12}')
        else:
            print(f'{name:<22}{cz(cost):>12}{cz(100 * (1 - cost / base), 1):>23} %')
    print('\nRezervace i Savings Plan se platí za každou hodinu termínu (730 h), i když VM neběží;')
    print('nevyužitý závazek Savings Planu propadá, pokud ho nespotřebuje jiná VM v rozsahu plánu.')
    for name, ri in (('1 rok', ri1), ('3 roky', ri3)):
        if ri:
            print(f'Bod zvratu rezervace {name}: VM musí běžet aspoň {cz(100 * ri / (payg * HOURS_PER_MONTH), 1)} % hodin.')


if __name__ == '__main__':
    main()
