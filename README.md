# Schermo estrazioni del Lotto

Pagina a schermo intero per la tabaccheria: ultima estrazione del Lotto, le 3 precedenti,
estrazioni delle feste, MillionDay, ritardatari, numeri più usciti nel mese e SimbolLotto.

## Come funziona

- **GitHub Actions** (`.github/workflows/aggiorna.yml`) avvia `aggiorna.py` ogni 5 minuti circa.
  Lo script scarica i numeri da lotto-italia.it e le statistiche da stampe.alecama.link e salva
  `dati.js` e `statistiche.js` solo quando c'è qualcosa di nuovo.
- **GitHub Pages** pubblica `index.html`: basta aprire l'indirizzo della pagina a schermo intero
  sul mini PC o sulla Fire Stick. La pagina ricarica i numeri da sola ogni 30 secondi.

## Cose da sapere

- Dopo un'estrazione i numeri compaiono di solito entro 5–20 minuti (GitHub a volte ritarda).
- Le durate delle schermate e le date delle feste si cambiano in `index.html`
  (parte "IMPOSTAZIONI"); le date delle feste anche in `aggiorna.py`.
- Per lanciare un aggiornamento a mano: scheda **Actions** → "Aggiorna numeri" → **Run workflow**.
- Fa fede il Bollettino Ufficiale. Il gioco è vietato ai minori e può causare dipendenza patologica.
