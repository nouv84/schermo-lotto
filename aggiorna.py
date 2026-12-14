#!/usr/bin/env python3
"""
Schermo estrazioni del Lotto - aggiornamento dei numeri (gira su GitHub Actions).

A ogni avvio (ogni 5 minuti circa) decide cosa serve scaricare e aggiorna:
  dati.js         ultima estrazione + 3 precedenti da lotto-italia.it
  statistiche.js  pagine di stampe.alecama.link (ritardatari, statistiche del mese,
                  Lotto di riserva con SimbolLotto, MillionDay)
Un file viene riscritto solo se qualcosa e' cambiato, cosi' l'archivio resta leggero.
"""
import json
import os
import re
import sys
import time
import urllib.request
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

CARTELLA = os.path.dirname(os.path.abspath(__file__))
FILE_DATI = os.path.join(CARTELLA, 'dati.js')
FILE_STAT = os.path.join(CARTELLA, 'statistiche.js')
BASE = 'https://www.lotto-italia.it/gdl/estrazioni-e-vincite'
BASE_STAT = 'https://stampe.alecama.link/data'
BROWSER = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
ROMA = ZoneInfo('Europe/Rome')
PAGINE = ['ritardatari', 'stat_lotto_mese', 'lotto', 'millionday']

# Estrazioni delle feste (fonte: lotto-italia.it). Per gli anni prossimi basta cambiare le date.
GIORNI_SALTATI = {'20261208', '20261225', '20261226'}               # niente estrazione
GIORNI_AGGIUNTI = {'20261209', '20261228', '20261229', '20261230'}  # estrazione spostata qui
GIORNI_ANTICIPATI = {'20261224', '20261231'}                        # estrazione alle 18:30

adesso = datetime.now(ROMA)
OGGI = adesso.strftime('%Y%m%d')
MINUTI = adesso.hour * 60 + adesso.minute
ADESSO_TXT = adesso.strftime('%Y-%m-%dT%H:%M:%S')


def log(msg):
    print(adesso.strftime('%H:%M') + '  ' + msg, flush=True)


# ---------- file ----------
def leggi_js(percorso, prefisso):
    try:
        t = open(percorso, encoding='utf-8').read().strip()
        return json.loads(t[len(prefisso):].rstrip(';'))
    except Exception:
        return None


def scrivi_js(percorso, prefisso, valore):
    with open(percorso, 'w', encoding='utf-8') as f:
        f.write(prefisso + json.dumps(valore, ensure_ascii=False, separators=(',', ':')) + ';')


def minuti_da(testo):
    if not testo:
        return 1e9
    try:
        t = datetime.strptime(testo, '%Y-%m-%dT%H:%M:%S').replace(tzinfo=ROMA)
        return (adesso - t).total_seconds() / 60
    except ValueError:
        return 1e9


# ---------- rete ----------
class NienteRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k):
        return None   # un rinvio = protezione anti-robot: lo si tratta come errore


apri = urllib.request.build_opener(NienteRedirect).open


def chiedi_ufficiale(percorso, corpo):
    req = urllib.request.Request(BASE + '/' + percorso, data=json.dumps(corpo).encode(),
                                 headers={'User-Agent': BROWSER, 'Content-Type': 'application/json'})
    with apri(req, timeout=30) as r:
        return json.loads(r.read().decode('utf-8'))


def scarica_pagina(nome):
    req = urllib.request.Request(BASE_STAT + '/' + nome + '.php', headers={'User-Agent': BROWSER})
    with apri(req, timeout=30) as r:
        return r.read().decode('utf-8', 'replace')


def riduci(html):
    """Tiene solo il corpo della pagina, senza stili e script."""
    i = html.find('<body')
    if i > 0:
        html = html[i:]
    for tag in ('script', 'style', 'select'):
        html = re.sub(r'<%s[\s\S]*?</%s>' % (tag, tag), '', html, flags=re.I)
    return re.sub(r'\n\s*\n', '\n', re.sub(r'[ \t]+', ' ', html))


def risultati_validi(r):
    return isinstance(r, dict) and r.get('esito') == 'OK' and len(r.get('estrazione') or []) >= 11


# ---------- calendario ----------
def inizio_estrazione(giorno):
    """Minuti dalla mezzanotte dell'estrazione del Lotto quel giorno; -1 = nessuna."""
    g = giorno.strftime('%Y%m%d')
    if g in GIORNI_SALTATI:
        return -1
    if g in GIORNI_ANTICIPATI:
        return 18 * 60 + 30
    if g in GIORNI_AGGIUNTI:
        return 20 * 60
    return 20 * 60 if giorno.isoweekday() in (2, 4, 5, 6) else -1   # mar, gio, ven, sab


def ultime_date():
    """Le date delle ultime 4 estrazioni gia' avvenute, dalla piu' recente."""
    date = []
    for indietro in range(3):
        a, m = adesso.year, adesso.month - indietro
        while m < 1:
            a, m = a - 1, m + 12
        giorni = chiedi_ufficiale('calendario-estrazioni-del-lotto.json', {'anno': str(a), 'mese': str(m)})
        if not isinstance(giorni, list):
            raise ValueError('calendario non valido')
        giorni = sorted((int(g) for g in giorni), reverse=True)
        if indietro == 0:
            giorni = [g for g in giorni if g <= adesso.day]
        date += ['%04d%02d%02d' % (a, m, g) for g in giorni]
        if len(date) >= 4:
            break
    if not date:
        raise ValueError('nessuna estrazione trovata')
    return date[:4]


# ---------- lavoro ----------
def main():
    dati = leggi_js(FILE_DATI, 'window.LOTTO_DATI = ') or {}
    stat = leggi_js(FILE_STAT, 'window.LOTTO_STATISTICHE = ') or {}
    dati_prima = json.dumps(dati, sort_keys=True)
    stat_prima = json.dumps(stat, sort_keys=True)

    inizio = inizio_estrazione(adesso)
    ha_oggi = dati.get('dataEstrazione') == OGGI
    sera = inizio >= 0 and inizio - 10 <= MINUTI <= inizio + 120 and not ha_oggi
    quarto = adesso.minute % 15 < 5   # vero circa una volta ogni 15 minuti

    # 1) Lotto dal sito ufficiale: ogni 5 minuti la sera di estrazione, altrimenti ogni 30
    nuova_estrazione = False
    if sera or minuti_da(dati.get('controllato')) >= 30:
        try:
            date = ultime_date()
            archivio = {}
            if dati.get('dataEstrazione'):
                archivio[dati['dataEstrazione']] = dati.get('risultati')
            for x in dati.get('precedenti') or []:
                archivio[x['dataEstrazione']] = x['risultati']
            if date[0] != dati.get('dataEstrazione'):
                r = chiedi_ufficiale('estrazioni-del-lotto.json', {'data': date[0]})
                if not risultati_validi(r):
                    raise ValueError('risultati non validi per il ' + date[0])
                archivio[date[0]] = r
                dati['dataEstrazione'] = date[0]
                dati['risultati'] = r
                dati['scaricato'] = ADESSO_TXT
                nuova_estrazione = True
                log('Scaricata l\'estrazione del ' + date[0])
            precedenti = []
            for d in date[1:]:
                if not risultati_validi(archivio.get(d)):
                    try:
                        time.sleep(2)
                        r = chiedi_ufficiale('estrazioni-del-lotto.json', {'data': d})
                        if risultati_validi(r):
                            archivio[d] = r
                            log('Scaricata l\'estrazione precedente del ' + d)
                    except Exception as e:
                        log('Estrazione precedente del %s: %s' % (d, e))
                if risultati_validi(archivio.get(d)):
                    precedenti.append({'dataEstrazione': d, 'risultati': archivio[d]})
            dati['precedenti'] = precedenti
            # il controllo si annota solo se c'e' una novita' o ogni mezz'ora (meno salvataggi)
            if nuova_estrazione or minuti_da(dati.get('controllato')) >= 30:
                dati['controllato'] = ADESSO_TXT
        except Exception as e:
            log('Sito ufficiale non disponibile: %s' % e)

    # 2) Pagine di stampe.alecama.link
    nomi = []
    if nuova_estrazione or minuti_da(dati.get('statControllato')) >= 120:
        if nuova_estrazione or quarto or minuti_da(dati.get('statControllato')) >= 1e8:
            nomi = list(PAGINE)
    else:
        fascia_md = 13 * 60 + 5 <= MINUTI <= 15 * 60 or 20 * 60 + 35 <= MINUTI <= 22 * 60 + 30
        riserva = inizio >= 0 and inizio + 5 <= MINUTI <= inizio + 150 and not ha_oggi and not nuova_estrazione
        if quarto and fascia_md:
            nomi.append('millionday')
        if quarto and riserva:
            nomi.append('lotto')
    riuscite = 0
    for nome in nomi:
        try:
            testo = scarica_pagina(nome)
            if len(testo) < 2000:
                raise ValueError('pagina troppo corta')
            riuscite += 1
            # MillionDay: dopo mezzanotte la pagina e' vuota fino alle 13:00; si tengono i numeri di ieri
            if nome == 'millionday' and 'class="pallina' not in testo and stat.get('millionday'):
                continue
            ridotta = riduci(testo)
            if stat.get(nome) != ridotta:
                stat[nome] = ridotta
                stat['scaricato'] = ADESSO_TXT
                log('Pagina cambiata: ' + nome)
        except Exception as e:
            log('Statistiche, errore su %s: %s' % (nome, e))
        time.sleep(2)
    if riuscite and len(nomi) == len(PAGINE):
        dati['statControllato'] = ADESSO_TXT

    if json.dumps(dati, sort_keys=True) != dati_prima:
        scrivi_js(FILE_DATI, 'window.LOTTO_DATI = ', dati)
        log('Salvato dati.js')
    if json.dumps(stat, sort_keys=True) != stat_prima:
        scrivi_js(FILE_STAT, 'window.LOTTO_STATISTICHE = ', stat)
        log('Salvato statistiche.js')


if __name__ == '__main__':
    main()
    sys.exit(0)
