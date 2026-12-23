# SCHERMO-LOTTO-AGGIORNA
# ------------------------------------------------------------------
#  Schermo estrazioni del Lotto - programma di aggiornamento
#  Scarica l'ultima estrazione da lotto-italia.it e la salva nel file
#  "dati.js", che la pagina "schermo.html" legge e mostra.
#  Resta acceso finche' il computer e' acceso.
# ------------------------------------------------------------------

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$cartella  = $PSScriptRoot
$fileDati  = Join-Path $cartella 'dati.js'
$fileTemp  = Join-Path $cartella 'dati.tmp'
$fileLog   = Join-Path $cartella 'registro.txt'
$base      = 'https://www.lotto-italia.it/gdl/estrazioni-e-vincite'
$browser   = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
$utf8      = New-Object System.Text.UTF8Encoding $false

# Statistiche (ritardatari, statistiche del mese, SimbolLotto) da stampe.alecama.link
$fileStat     = Join-Path $cartella 'statistiche.js'
$fileStatTemp = Join-Path $cartella 'statistiche.tmp'
$baseStat     = 'https://stampe.alecama.link/data'
$oreTraStatistiche = 2

# Nuove versioni della pagina e di questo programma: ogni ora si controlla GitHub
$baseVersioni = 'https://raw.githubusercontent.com/nouv84/schermo-lotto/main'
$filePagina   = Join-Path $cartella 'schermo.html'
$fileAvvio    = Join-Path $cartella 'AVVIA.bat'

function Scrivi-Registro([string]$messaggio) {
    $riga = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $messaggio
    try {
        Add-Content -Path $fileLog -Value $riga -Encoding UTF8
        $righe = @(Get-Content -Path $fileLog -Encoding UTF8)
        if ($righe.Count -gt 1000) {
            $righe[-500..-1] | Set-Content -Path $fileLog -Encoding UTF8
        }
    } catch { }
}

function Chiedi-Al-Sito([string]$indirizzo, $corpo) {
    $json = $corpo | ConvertTo-Json -Compress
    return Invoke-RestMethod -Uri $indirizzo -Method Post -Body $json `
        -ContentType 'application/json' -UserAgent $browser -TimeoutSec 30
}

# Restituisce le date delle ultime 4 estrazioni gia' avvenute, dalla piu' recente
# (es. "20261205", "20261204", "20261203", "20261201")
function Trova-Ultime-Estrazioni {
    $oggi = Get-Date
    $date = @()
    foreach ($mesiIndietro in 0, 1, 2) {
        $mese = $oggi.AddMonths(-$mesiIndietro)
        $risposta = Chiedi-Al-Sito "$base/calendario-estrazioni-del-lotto.json" @{
            anno = [string]$mese.Year
            mese = [string]$mese.Month
        }
        if ($risposta -is [string]) { throw 'Il sito ha risposto in modo inatteso (calendario).' }
        $giorni = @($risposta | ForEach-Object { [int]$_ })
        if ($mesiIndietro -eq 0) { $giorni = @($giorni | Where-Object { $_ -le $oggi.Day }) }
        foreach ($giorno in @($giorni | Sort-Object -Descending)) {
            $date += (Get-Date -Year $mese.Year -Month $mese.Month -Day $giorno).ToString('yyyyMMdd')
        }
        if ($date.Count -ge 4) { break }
    }
    if ($date.Count -eq 0) { throw 'Nessuna estrazione trovata negli ultimi mesi.' }
    return ,@($date | Select-Object -First 4)
}

function Risultati-Validi($risposta) {
    return -not ($risposta -is [string] -or $risposta.esito -ne 'OK' -or @($risposta.estrazione).Count -lt 11)
}

function Salva-Dati {
    # la pagina si ricarica da sola quando questo numero cambia (pagina nuova)
    try { $script:dati['versionePagina'] = [string](Get-Item $filePagina).LastWriteTimeUtc.Ticks } catch { }
    $testo = 'window.LOTTO_DATI = ' + ($script:dati | ConvertTo-Json -Depth 10 -Compress) + ';'
    [System.IO.File]::WriteAllText($fileTemp, $testo, $utf8)
    Move-Item -Path $fileTemp -Destination $fileDati -Force
}

function Testo-Uguale([string]$a, [string]$b) {
    return ($a -replace "`r`n", "`n").TrimEnd() -eq ($b -replace "`r`n", "`n").TrimEnd()
}

function Scrivi-File([string]$percorso, [string]$testo) {
    $testo = ($testo -replace "`r`n", "`n") -replace "`n", "`r`n"
    [System.IO.File]::WriteAllText("$percorso.nuovo", $testo, $utf8)
    Move-Item -Path "$percorso.nuovo" -Destination $percorso -Force
}

# Scarica da GitHub le versioni nuove di pagina, avvio e programma.
# Ogni file viene controllato prima di sostituire quello vecchio.
function Aggiorna-Versioni {
    $t = '?t=' + [DateTime]::UtcNow.Ticks
    try {
        $nuova = Scarica-Pagina "$baseVersioni/schermo.html$t"
        if ($nuova.Length -gt 20000 -and $nuova.Contains('SCHERMO-LOTTO-PAGINA') -and $nuova.TrimEnd().EndsWith('</html>')) {
            $attuale = ''
            if (Test-Path $filePagina) { $attuale = [System.IO.File]::ReadAllText($filePagina, $utf8) }
            if (-not (Testo-Uguale $nuova $attuale)) {
                Scrivi-File $filePagina $nuova
                Scrivi-Registro 'Pagina aggiornata da GitHub.'
                if ($script:dati) { Salva-Dati }
            }
        } else { Scrivi-Registro 'GitHub: pagina scaricata non valida, tengo quella attuale.' }
    } catch { Scrivi-Registro ('GitHub, pagina: ' + $_.Exception.Message) }

    try {
        $nuovo = Scarica-Pagina "$baseVersioni/AVVIA.bat$t"
        if ($nuovo.Contains('SCHERMO-LOTTO-AVVIO') -and $nuovo.Contains('msedge')) {
            $attuale = ''
            if (Test-Path $fileAvvio) { $attuale = [System.IO.File]::ReadAllText($fileAvvio) }
            if (-not (Testo-Uguale $nuovo $attuale)) {
                Scrivi-File $fileAvvio $nuovo
                Scrivi-Registro 'AVVIA.bat aggiornato da GitHub.'
            }
        }
    } catch { Scrivi-Registro ('GitHub, avvio: ' + $_.Exception.Message) }

    try {
        $nuovo = Scarica-Pagina "$baseVersioni/aggiorna.ps1$t"
        $tok = $null; $err = $null
        [void][System.Management.Automation.Language.Parser]::ParseInput($nuovo, [ref]$tok, [ref]$err)
        $mio = [System.IO.File]::ReadAllText($PSCommandPath)
        if ($nuovo.Contains('SCHERMO-LOTTO-AGGIORNA') -and @($err).Count -eq 0 -and -not (Testo-Uguale $nuovo $mio)) {
            Scrivi-File $PSCommandPath $nuovo
            Scrivi-Registro 'Programma aggiornato da GitHub: riparte con la versione nuova.'
            $segnale.ReleaseMutex()
            $segnale.Dispose()
            Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
                '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$PSCommandPath`"")
            exit
        }
    } catch { Scrivi-Registro ('GitHub, programma: ' + $_.Exception.Message) }
}

function Scarica-Pagina([string]$indirizzo) {
    $r = Invoke-WebRequest -Uri $indirizzo -UseBasicParsing -UserAgent $browser -TimeoutSec 30
    return [System.Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
}

# Scarica le pagine delle statistiche; se una non arriva, tiene quella vecchia
function Aggiorna-Statistiche([string[]]$nomi = @('ritardatari', 'stat_lotto_mese', 'lotto', 'millionday')) {
    $riuscite = 0
    foreach ($nome in $nomi) {
        try {
            $testo = Scarica-Pagina "$baseStat/$nome.php"
            if ($testo.Length -lt 2000) { throw 'pagina troppo corta' }
            # a volte il sito risponde con una pagina di attesa anti-robot: non si salva
            $segno = @{ ritardatari = 'ruota-card'; stat_lotto_mese = 'cella-num-singolo'; lotto = 'num-estratto'; millionday = 'orario-header' }[$nome]
            if ($segno -and -not $testo.Contains($segno)) { throw 'pagina non valida (attesa anti-robot?), tengo la precedente' }
            # MillionDay: dopo mezzanotte la pagina e' vuota fino alle 13:00;
            # in quel caso si tengono i numeri del giorno prima.
            if ($nome -eq 'millionday' -and $testo -notmatch 'class="pallina') {
                if (-not $script:stat.Contains('millionday')) { $script:stat[$nome] = $testo }
                $riuscite++
                continue
            }
            $script:stat[$nome] = $testo
            $riuscite++
        } catch {
            Scrivi-Registro ("Statistiche, errore su ${nome}: " + $_.Exception.Message)
        }
        Start-Sleep -Seconds 5
    }
    if ($riuscite -gt 0) {
        $script:stat['scaricato'] = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss')
        $testo = 'window.LOTTO_STATISTICHE = ' + ($script:stat | ConvertTo-Json -Compress) + ';'
        [System.IO.File]::WriteAllText($fileStatTemp, $testo, $utf8)
        Move-Item -Path $fileStatTemp -Destination $fileStat -Force
        Scrivi-Registro "Statistiche aggiornate ($riuscite pagine su $($nomi.Count))."
    }
    return ($riuscite -gt 0)
}

# Estrazioni delle feste (fonte: lotto-italia.it). Per gli anni prossimi basta
# cambiare queste date (formato anno-mese-giorno senza trattini).
$giorniSaltati    = @('20261208', '20261225', '20261226')   # niente estrazione
$giorniAggiunti   = @('20261209', '20261228', '20261229', '20261230')   # estrazione spostata qui
$giorniAnticipati = @('20261224', '20261231')   # estrazione alle 18:30 invece che alle 20:00

# A che ora (in minuti dalla mezzanotte) c'e' l'estrazione del Lotto in quel giorno; -1 = nessuna
function Inizio-Estrazione([datetime]$giorno) {
    $g = $giorno.ToString('yyyyMMdd')
    if ($giorniSaltati -contains $g) { return -1 }
    if ($giorniAnticipati -contains $g) { return (18 * 60 + 30) }
    if ($giorniAggiunti -contains $g) { return (20 * 60) }
    if (@(2, 4, 5, 6) -contains [int]$giorno.DayOfWeek) { return (20 * 60) }
    return -1
}

# Se il programma e' gia' in funzione, non ne avvia un secondo
$segnale = New-Object System.Threading.Mutex($false, 'Local\SchermoLottoAggiornamento')
if (-not $segnale.WaitOne(0)) { exit }

Scrivi-Registro 'Programma avviato.'
$script:dati = $null
$archivio = @{}   # estrazioni precedenti gia' scaricate (data -> risultati)
$ultimaScaricata = ''
$script:stat = [ordered]@{}
$ultimaStat = [datetime]::MinValue
$giaMostrata = ''
$ultimoMD = [datetime]::MinValue
$ultimoRiserva = [datetime]::MinValue
$ultimoControlloVersioni = [datetime]::MinValue

while ($true) {
    $adesso = Get-Date

    # Una volta all'ora: versioni nuove da GitHub
    if (($adesso - $ultimoControlloVersioni).TotalMinutes -ge 60) {
        $ultimoControlloVersioni = $adesso
        Aggiorna-Versioni
    }
    try {
        $ultimeDate = Trova-Ultime-Estrazioni
        $dataEstrazione = $ultimeDate[0]
        if ($dataEstrazione -ne $ultimaScaricata) {
            $risposta = Chiedi-Al-Sito "$base/estrazioni-del-lotto.json" @{ data = $dataEstrazione }
            if (-not (Risultati-Validi $risposta)) {
                throw "Risultati non validi per l'estrazione del $dataEstrazione."
            }
            $script:dati = [ordered]@{
                dataEstrazione = $dataEstrazione
                risultati      = $risposta
                scaricato      = $adesso.ToString('yyyy-MM-ddTHH:mm:ss')
                controllato    = $adesso.ToString('yyyy-MM-ddTHH:mm:ss')
                precedenti     = @()
            }
            $archivio[$dataEstrazione] = $risposta
            $ultimaScaricata = $dataEstrazione
            Scrivi-Registro "Scaricata l'estrazione del $dataEstrazione."
        } else {
            $script:dati.controllato = $adesso.ToString('yyyy-MM-ddTHH:mm:ss')
        }

        # Le 3 estrazioni precedenti: si scaricano solo quelle che mancano
        $precedenti = @()
        foreach ($d in @($ultimeDate | Select-Object -Skip 1)) {
            if (-not $archivio.ContainsKey($d)) {
                try {
                    Start-Sleep -Seconds 3
                    $r = Chiedi-Al-Sito "$base/estrazioni-del-lotto.json" @{ data = $d }
                    if (Risultati-Validi $r) { $archivio[$d] = $r; Scrivi-Registro "Scaricata l'estrazione precedente del $d." }
                } catch {
                    Scrivi-Registro ("Estrazione precedente del ${d}: " + $_.Exception.Message)
                }
            }
            if ($archivio.ContainsKey($d)) { $precedenti += [ordered]@{ dataEstrazione = $d; risultati = $archivio[$d] } }
        }
        $script:dati.precedenti = $precedenti
        foreach ($vecchia in @($archivio.Keys)) { if ($ultimeDate -notcontains $vecchia) { $archivio.Remove($vecchia) } }
        Salva-Dati
    } catch {
        Scrivi-Registro ('Errore: ' + $_.Exception.Message)
    }

    # Statistiche: subito dopo una nuova estrazione e poi ogni 2 ore
    $nuovaEstrazione = ($ultimaScaricata -ne '' -and $ultimaScaricata -ne $giaMostrata)
    if ($nuovaEstrazione -or ((Get-Date) - $ultimaStat).TotalHours -ge $oreTraStatistiche) {
        try {
            if (Aggiorna-Statistiche) { $ultimaStat = Get-Date }
            else { $ultimaStat = (Get-Date).AddHours(-$oreTraStatistiche).AddMinutes(30) }
        } catch {
            Scrivi-Registro ('Errore statistiche: ' + $_.Exception.Message)
            $ultimaStat = (Get-Date).AddHours(-$oreTraStatistiche).AddMinutes(30)
        }
        $giaMostrata = $ultimaScaricata
    }

    # MillionDay: dopo le estrazioni delle 13:00 e delle 20:30 controlla ogni 15 minuti
    $minutiOra = (Get-Date).Hour * 60 + (Get-Date).Minute
    $fasciaMD = ($minutiOra -ge (13 * 60 + 5) -and $minutiOra -le (15 * 60)) -or
                ($minutiOra -ge (20 * 60 + 35) -and $minutiOra -le (22 * 60 + 30))
    if ($fasciaMD -and ((Get-Date) - $ultimoMD).TotalMinutes -ge 14) {
        try { [void](Aggiorna-Statistiche @('millionday')) } catch { Scrivi-Registro ('Errore MillionDay: ' + $_.Exception.Message) }
        $ultimoMD = Get-Date
    }

    # Riserva per il Lotto: se il sito ufficiale non ha ancora dato i numeri di stasera,
    # le sere di estrazione (di solito dalle 20:05 alle 22:30) controlla stampe.alecama.link ogni 15 minuti
    $inizio = Inizio-Estrazione (Get-Date)
    $sera = $inizio -ge 0 -and $minutiOra -ge ($inizio + 5) -and $minutiOra -le ($inizio + 150)
    if ($sera -and $ultimaScaricata -ne (Get-Date).ToString('yyyyMMdd') -and ((Get-Date) - $ultimoRiserva).TotalMinutes -ge 14) {
        try { [void](Aggiorna-Statistiche @('lotto')) } catch { Scrivi-Registro ('Errore riserva Lotto: ' + $_.Exception.Message) }
        $ultimoRiserva = Get-Date
    }

    # Le sere di estrazione (di solito dalle 19:50 alle 22:00) controlla
    # ogni 2 minuti finche' non arrivano i numeri nuovi; altrimenti ogni 15 minuti.
    $oggiStringa = $adesso.ToString('yyyyMMdd')
    $minuti = $adesso.Hour * 60 + $adesso.Minute
    $inizio = Inizio-Estrazione $adesso
    if ($inizio -ge 0 -and $minuti -ge ($inizio - 10) -and $minuti -le ($inizio + 120) -and $ultimaScaricata -ne $oggiStringa) {
        Start-Sleep -Seconds 120
    } else {
        Start-Sleep -Seconds 900
    }
}
