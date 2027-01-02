<#
.SYNOPSIS
  setup-apps: Portable Apps aus GitHub-Releases installieren und aktualisieren, ohne Adminrechte.

.DESCRIPTION
  Liest eine App-Liste (CSV), prüft je App die neueste Version (GitHub Releases API),
  vergleicht nach SemVer und installiert portable nach <AppDir>\<Name>-<Version>\.
  Eine Junction <AppDir>\<Name> zeigt auf die aktuelle Version, im Startmenü (Benutzer)
  liegt eine Verknüpfung unter "Portable Apps", dazu der Eintrag "Setup-Apps Script"
  für dieses Skript selbst.

  Automatisch: -InstallTask (Menü [6] > [5]) legt einen täglichen Task für den
  angemeldeten Benutzer an, ohne Adminrechte. Er aktualisiert nur, was installiert
  ist, und loggt nach <AppDir>\setup-apps-Cache\logs.

  Als SYSTEM läuft das Skript nie: es liegt in einem Ordner, den der Benutzer
  ändern darf, er könnte sonst eigenen Code als SYSTEM starten.
  Erhöht läuft es nur mit -AllowElevated (Alias -AllowAdmin). Erhöht werden keine
  Startmenü-Verknüpfungen angelegt, sie würden im Profil des erhöhten Kontos landen
  statt beim Benutzer; der Eintrag "Setup-Apps Script" entsteht beim nächsten
  normalen Lauf.

  Woher die App-Liste kommt (in dieser Reihenfolge):
    1. Online-Liste: -ListUrl / -Repo, sonst aus setup-apps.config.json,
       sonst https://raw.githubusercontent.com/josy1024/setup-apps/main/apps.csv
    2. Fällt online aus: apps.csv neben diesem Skript (Repo-Checkout)
    2b. Eigene Weblisten (CustomLists in setup-apps.config.json, Menü [3] > [2] oder
       -AddList <Link>): werden bei jedem Start zuerst aktualisiert und robust
       in <AppDir>\setup-apps-Cache\lists gecacht. Fällt der Abruf aus oder liefert er nichts
       Gültiges, gilt die letzte gute Cache-Kopie; kaputte Zeilen werden
       übersprungen, eine gute Kopie wird nie durch eine leere ersetzt.
    3. Eigene Ergänzungen: %APPDATA%\setup-apps\apps.local.csv (gewinnt bei gleichem Namen)

  Neue Software kommt per Menü [3] > [1] oder -Add <github-Link> dazu: Link einfügen,
  portables Release-Asset auswählen, der Eintrag landet in apps.local.csv.

  Git-Ordner (GitFolders in setup-apps.config.json, Menü [3] > [5] oder
  -AddGit <Repo> -GitPath <Pfad>): lokale Arbeitskopien, die bei [1]/-Update
  Ist der Pfad schon ein Git-Repo, genügt -GitPath <Pfad> allein: Repo
  (origin) und Branch werden aus dem Ordner ausgelesen und übernommen,
  im Menü gibt es dafür auch Vorschläge vorhandener Git-Ordner.
  mit aktualisiert werden (klonen oder pull --ff-only). Pfade werden in
  $env:-Form gespeichert, z. B. $env:APPDATA\PrusaSlicer3-dev\lua, und erst
  zur Laufzeit aufgelöst. Lokale Änderungen werden nie überschrieben:
  dirty oder divergiert = Warnung und überspringen, kein Reset/Force.
  Config bearbeiten: -Config <Pfad> öffnet eine .env im json-config-editor
  (Menü [2] > [4] oder [5] > [5]). Fehlt die .env, wird sie aus
  .example.env/.env.example daneben kopiert, nie überschrieben. Mit
  -ConfigDir <Ordner> liegt die echte .env woanders als die Beispiel-Datei
  (Beispiel im Repo, .env in der Config). -Config ohne Pfad sucht .env und
  Beispiel-Dateien in den Programmordnern (aktuelle Version über Junction),
  den Git-Ordnern, %APPDATA%\<Programm> und setup-apps-Config (max. 3 Ebenen
  tief, keine alten Versionen, kein Cache, kein .git) und schlägt die Funde
  mit Zustand vor. Läuft ohne Listen-Abruf, also schnell und offline.
  Menü [2] Apps kann installierte Programme auch direkt starten ([2] > [3],
  Exe über die Junction, also immer die aktuelle Version).

  Beim ersten Start im Menü fragt das Skript nach Online-Liste und Zielordner und
  speichert beides in %APPDATA%\setup-apps\setup-apps.config.json.

  CSV-Spalten:
    Name          Anzeigename, zugleich Ordner-Präfix
    Type          github | url
    Source        github: owner/repo   url: direkte Download-URL
    AssetPattern  Regex auf den Asset-Dateinamen (github)
    Channel       stable (ohne Pre-Releases) | pre (neuester inkl. Beta/RC)
    TagFilter     optionaler Regex auf den Release-Tag (z.B. ^version_3\.)
    Exe           Programmdatei für die Verknüpfung (wird notfalls gesucht)
    Description   frei

  Status: fehlt | Update (installiert < neueste) | aktuell | neuer (installiert > neueste,
  wird bei Updates nicht angefasst). Verglichen wird nach SemVer, siehe Compare-Version.

.EXAMPLE
  .\Setup-Apps.ps1                          # Menü (beim ersten Start mit Einrichtung)
  .\Setup-Apps.ps1 -List                    # Status aller Apps
  .\Setup-Apps.ps1 -Update                  # nur veraltete/fehlende installieren
  .\Setup-Apps.ps1 -Install FreeCAD,OpenSCAD
  .\Setup-Apps.ps1 -All -DryRun             # zeigen, was passieren würde
  .\Setup-Apps.ps1 -Prune -Keep 2           # alte, vom Skript installierte Versionen löschen
  .\Setup-Apps.ps1 -Repo someone/my-apps -List           # andere Liste (owner/repo)
  .\Setup-Apps.ps1 -ListUrl https://example.org/apps.csv  # andere Liste (URL)
  .\Setup-Apps.ps1 -LocalOnly               # ohne Online-Liste
  .\Setup-Apps.ps1 -Configure               # Einrichtung erneut
  .\Setup-Apps.ps1 -SelfUpdate              # selbst aktualisieren (Release-ZIP, im Checkout git pull)
  .\Setup-Apps.ps1 -Check                   # Optimierung: Programme da, Junction/Verknuepfung aktuell?
  .\Setup-Apps.ps1 -Update -InstalledOnly   # nur aktualisieren, was schon installiert ist
  .\Setup-Apps.ps1 -InstallTask             # täglich automatisch aktualisieren (-RemoveTask = aus)
  .\Setup-Apps.ps1 -Add https://github.com/owner/repo   # Software per Link aufnehmen
  .\Setup-Apps.ps1 -AddList https://example.org/apps.csv  # eigene Webliste aufnehmen
  .\Setup-Apps.ps1 -AddGit josy1024/prusaslicer-lua -GitPath "$env:APPDATA\PrusaSlicer3-dev\lua"  # Git-Ordner aufnehmen
  .\Setup-Apps.ps1 -GitPath "$env:APPDATA\PrusaSlicer3-dev\lua"  # vorhandenes Repo übernehmen (Repo/Branch aus dem Ordner)
  .\Setup-Apps.ps1 -Config                              # .env-Dateien suchen und vorschlagen
  .\Setup-Apps.ps1 -Config C:\Tools\skript\.env       # .env im json-config-editor bearbeiten
  .\Setup-Apps.ps1 -Config "$env:APPDATA\PrusaSlicer3-dev\lua\tools\.env.example" -ConfigDir "$env:APPDATA\prusaslicer-lua"
#>
[CmdletBinding()]
param(
    [string[]]$Install,
    [switch]$All,
    [switch]$Update,
    [switch]$InstalledOnly,
    [switch]$Log,
    [switch]$InstallTask,
    [switch]$RemoveTask,
    [switch]$List,
    [switch]$DryRun,
    [switch]$Prune,
    [int]$Keep = 2,
    [switch]$NoShortcut,
    [string]$AppDir,
    [string]$Repo,
    [string]$Branch = 'main',
    [Alias('RemoteList')][string]$ListUrl,
    [switch]$LocalOnly,
    [switch]$Configure,
    [switch]$SelfUpdate,
    [switch]$Check,
    [string]$Add,
    [string]$AddList,
    [string]$AddGit,
    [string]$GitPath,
    [string]$GitBranch,
    [string]$GitName,
    [Alias('Config')][switch]$ConfigMode,
    [Parameter(Position = 0)][string]$ConfigPath,
    [Alias('ConfigDir')][string]$ConfigDirParam,
    [switch]$Help,
    [Alias('AllowAdmin')][switch]$AllowElevated
)

# Über Setup-Apps.cmd oder pwsh -File kommt "A,B" als ein einziger Text an
if ($Install) { $Install = @($Install -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$ScriptDir      = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoList       = Join-Path $ScriptDir 'apps.csv'
$DefaultListUrl = 'https://raw.githubusercontent.com/josy1024/setup-apps/main/apps.csv'
$script:Version = '1.10.0'
$Interactive    = -not ($Install -or $All -or $Update -or $List -or $Prune -or $SelfUpdate -or $Check -or $Add -or $AddList -or $AddGit -or $GitPath -or $ConfigMode -or $InstallTask -or $RemoveTask -or $Help)
# -Config/-ConfigDir gleich sichern. Parameter heißen intern ConfigMode/
# ConfigDirParam, weil $config und $ConfigDir weiter unten die eigenen
# Settings von setup-apps sind (Kollision = Startfehler in 1.9.1).
# -Config ist ein Schalter, der Pfad kommt positional dahinter, damit
# "-Config" ohne Pfad die Vorschlagsliste zeigen kann.
$script:EnvConfigRequested = [bool]$ConfigMode
$script:EnvConfigPath = $ConfigPath
$script:EnvConfigDir  = $ConfigDirParam

# === BEGIN embedded RelaxedIT.ConsoleMenu (source: josy1024/RelaxedIT src/RelaxedIT.ConsoleMenu) - do not edit here, run tools/Sync-ConsoleMenu.ps1 ===
# embedded-sha256: 5e273b9b44f3a998f6a34e54897ed0b01935bc9c8f9f9777ee1ced67742a93ba
# --- RelaxedNight / Cyberpunk: semantische Farben, a11y ---------------------
# Cyan=Navigation/Hotkeys, Yellow=Aktion/Warnung, Green=ok/aktuell,
# Red=Fehler, Gray=sekundaer (nicht zu dunkel, RDP/Tageslicht), White=Text.
# Farbe ist nur Verstaerker, der Text traegt die Information immer selbst.
# NO_COLOR oder umgeleitete Ausgabe = Plaintext.
$script:SemanticColors = @{
    Nav = 'Cyan'; Action = 'Yellow'; Warn = 'Yellow'; Ok = 'Green'
    Error = 'Red'; Muted = 'Gray'; Text = 'White'
}
$script:NoColor = [bool]$env:NO_COLOR -or [Console]::IsOutputRedirected
$script:InputRedirected = [Console]::IsInputRedirected
# als Variable, damit die Tests Tasten einspielen koennen
$script:ReadKey = { [Console]::ReadKey($true) }

function Get-SemanticColor([string]$name) {
    if ($script:SemanticColors.ContainsKey($name)) { return $script:SemanticColors[$name] }
    return 'White'
}

function Get-PlainText($segments) {
    return (($segments | ForEach-Object { [string]$_.Text }) -join '')
}

function Show-SafeColorText {
    param(
        [string]$Text,
        [string]$Color = 'Text',
        $Segments,
        [switch]$NoNewline
    )
    if (-not $Segments) { $Segments = @(@{ Text = $Text; Color = $Color }) }
    if ($script:NoColor) {
        Write-Host (Get-PlainText $Segments) -NoNewline:$NoNewline
        return
    }
    foreach ($seg in $Segments) {
        Write-Host ([string]$seg.Text) -ForegroundColor (Get-SemanticColor ([string]$seg.Color)) -NoNewline
    }
    if (-not $NoNewline) { Write-Host '' }
}

# Menuezeile: Hotkey cyan, Label weiss, Zusatz/ Pfeil gedaempft
function Write-MenuItem([string]$key, [string]$label, [string]$suffix = '', [string]$keyColor = 'Nav', [string]$labelColor = 'Text', [string]$suffixColor = 'Muted') {
    Show-SafeColorText -Segments @(
        @{ Text = "  [$key] "; Color = $keyColor }
        @{ Text = $label; Color = $labelColor }
        @{ Text = $suffix; Color = $suffixColor }
    )
}

function Read-MenuChoice {
    Show-SafeColorText -Text 'Auswahl: ' -Color Nav -NoNewline
    $answer = $null
    try { $answer = Read-Host -ErrorAction Stop } catch { throw "Menue: keine Eingabe moeglich ($($_.Exception.Message))" }
    # $null = Eingabe zu Ende, eine leere Zeile waere ''
    if ($null -eq $answer) { throw 'Menue: keine Eingabe moeglich (Eingabe ist zu Ende)' }
    return $answer.Trim().ToLower()
}


# --- Cursor-Menü: Pfeile hoch/runter, graue Auswahlzeile ---------------------
$script:MenuSelection = @{}

function Move-MenuSelection([int]$index, [int]$count, [int]$delta) {
    if ($count -le 0) { return 0 }
    return (($index + $delta) % $count + $count) % $count
}

function New-MenuItem([string]$key, [string]$label, [string]$suffix = '', [string]$keyColor = 'Nav', [string]$labelColor = 'Text', [string]$suffixColor = 'Muted') {
    return @{ Key = $key; Label = $label; Suffix = $suffix; KeyColor = $keyColor; LabelColor = $labelColor; SuffixColor = $suffixColor }
}

function Write-CursorMenuItems($items, [int]$selected) {
    # nie breiter als das Fenster: eine umgebrochene Zeile bringt das Neuzeichnen durcheinander
    $max = 0
    try { $max = [Console]::WindowWidth - 1 } catch { }
    if ($max -le 0) { $max = [int]::MaxValue }
    $width = [Math]::Min(78, $max)
    for ($i = 0; $i -lt $items.Count; $i++) {
        $item = $items[$i]
        $marker = if ($i -eq $selected) { '> ' } else { '  ' }
        $label = [string]$item.Label
        $suffix = [string]$item.Suffix
        # zu lang: Label kuerzen, der Zusatz (z.B. Anzahl) bleibt solange es geht
        $room = [Math]::Max(0, $max - "$marker[$($item.Key)] ".Length)
        if ($suffix.Length -gt $room) { $suffix = $suffix.Substring(0, $room) }
        $room -= $suffix.Length
        if ($label.Length -gt $room) {
            $label = if ($room -gt 2) { $label.Substring(0, $room - 2) + '..' } else { $label.Substring(0, $room) }
        }
        $pad = ' ' * [Math]::Max(0, $width - "$marker[$($item.Key)] $label$suffix".Length)
        if ($i -eq $selected) {
            Write-Host "$marker[$($item.Key)] " -ForegroundColor Cyan -BackgroundColor DarkGray -NoNewline
            Write-Host "$label$suffix$pad" -ForegroundColor White -BackgroundColor DarkGray
        } else {
            Show-SafeColorText -Segments @(
                @{ Text = "$marker[$($item.Key)] "; Color = $item.KeyColor }
                @{ Text = $label; Color = $item.LabelColor }
                @{ Text = "$suffix$pad"; Color = $item.SuffixColor }
            )
        }
    }
    $hint = '  Pfeile hoch/runter, Enter = wählen, Esc = zurück, Hotkeys gehen direkt'
    if ($hint.Length -gt $max) { $hint = $hint.Substring(0, $max) }
    Show-SafeColorText $hint -Color Muted
}

# Gibt den Key vom gewählten Eintrag zurück oder $escapeKey (Esc), sonst nichts.
# Fallback auf Texteingabe, wenn keine interaktive Konsole da ist
# (umgeleitet, NO_COLOR, ReadKey geht nicht). Wirft, wenn keine Eingabe kommt.
function Invoke-CursorMenu([string]$name, $items, [string]$escapeKey = 'z') {
    $items = @($items | Where-Object { $_ })
    $reason = ''
    if ($script:InputRedirected) { $reason = 'Eingabe ist umgeleitet' }
    elseif ($script:NoColor) { $reason = 'NO_COLOR oder umgeleitete Ausgabe' }
    else {
        $selected = 0
        if ($script:MenuSelection.ContainsKey($name)) {
            $selected = [Math]::Max(0, [Math]::Min([int]$script:MenuSelection[$name], $items.Count - 1))
        }
        $startRow = $null
        try { $startRow = [Console]::CursorTop } catch { }
        try {
            try { [Console]::CursorVisible = $false } catch { }
            while ($true) {
                if ($null -ne $startRow) {
                    try { [Console]::SetCursorPosition(0, $startRow) } catch { $startRow = $null }
                }
                Write-CursorMenuItems $items $selected
                # am unteren Rand hat das Zeichnen gescrollt: Startzeile von unten neu rechnen
                if ($null -ne $startRow) { $startRow = [Math]::Max(0, [Console]::CursorTop - $items.Count - 1) }
                $key = & $script:ReadKey
                $picked = $null
                switch ($key.Key) {
                    'UpArrow'   { $selected = Move-MenuSelection $selected $items.Count -1 }
                    'DownArrow' { $selected = Move-MenuSelection $selected $items.Count 1 }
                    'Enter'     { if ($items.Count) { $picked = [string]$items[$selected].Key } }
                    'Escape'    { $picked = $escapeKey }
                    default {
                        # Hotkey vom Eintrag geht vor j/k, unbekannte Tasten machen nichts
                        $ch = [string]$key.KeyChar
                        $hit = $items | Where-Object { [string]$_.Key -eq $ch } | Select-Object -First 1
                        if ($hit) { $picked = [string]$hit.Key }
                        elseif ($ch -eq $escapeKey) { $picked = $escapeKey }
                        elseif ($ch -eq 'k') { $selected = Move-MenuSelection $selected $items.Count -1 }
                        elseif ($ch -eq 'j') { $selected = Move-MenuSelection $selected $items.Count 1 }
                    }
                }
                if ($null -ne $picked) {
                    $script:MenuSelection[$name] = $selected
                    return $picked
                }
            }
        } catch {
            $reason = "Cursor-Menü geht hier nicht: $($_.Exception.Message)"
        } finally {
            try { [Console]::CursorVisible = $true } catch { }
        }
    }

    Show-SafeColorText "  (Texteingabe, $reason)" -Color Muted
    foreach ($item in $items) { Write-MenuItem $item.Key $item.Label $item.Suffix $item.KeyColor $item.LabelColor $item.SuffixColor }
    Write-Host ''
    while ($true) {
        $answer = Read-MenuChoice
        $hit = $items | Where-Object { [string]$_.Key -eq $answer } | Select-Object -First 1
        if ($hit) { return [string]$hit.Key }
        if ($answer -eq $escapeKey) { return $escapeKey }
        Show-SafeColorText "  '$answer' gibt es nicht ($escapeKey = zurück)" -Color Warn
    }
}
# === END embedded RelaxedIT.ConsoleMenu ===

# Ja/Nein-Frage: j, ja, y, yes, ok sind Ja. Alles andere (n, nein, no, Enter) ist Nein.
function Test-YesAnswer([string]$answer) { return ($answer.Trim() -in 'j', 'ja', 'y', 'yes', 'ok') }
function Read-YesNo([string]$question) { return (Test-YesAnswer (Read-Host "$question (j/n)")) }
function Show-Help {
    $lines = @(
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = '                          # Menue'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-List'; Color = 'Action' }, @{ Text = '                    # Status aller Apps'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-Update'; Color = 'Action' }, @{ Text = '                  # veraltete/fehlende installieren'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-InstallTask'; Color = 'Action' }, @{ Text = '             # täglich automatisch aktualisieren'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-Add'; Color = 'Action' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '<github-link>'; Color = 'Error' }, @{ Text = '       # Software per Link aufnehmen'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-AddList'; Color = 'Action' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '<weblink>'; Color = 'Error' }, @{ Text = '       # eigene Webliste aufnehmen'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-AddGit'; Color = 'Action' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '<repo> -GitPath <pfad>'; Color = 'Error' }, @{ Text = '  # Git-Ordner aufnehmen'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-Install'; Color = 'Action' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '<Name,Name>'; Color = 'Error' }, @{ Text = '       # bestimmte Apps installieren'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-SelfUpdate'; Color = 'Action' }, @{ Text = '              # setup-apps selbst aktualisieren'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-Check'; Color = 'Action' }, @{ Text = '                   # Optimierung pruefen'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-Config'; Color = 'Action' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '[<pfad>]'; Color = 'Error' }, @{ Text = '        # .env bearbeiten, ohne Pfad Vorschläge suchen'; Color = 'Muted' })
        @(@{ Text = '.\Setup-Apps.ps1'; Color = 'Nav' }, @{ Text = ' '; Color = 'Text' }, @{ Text = '-Help'; Color = 'Action' }, @{ Text = '                    # diese Hilfe'; Color = 'Muted' })
    )
    Show-SafeColorText -Text 'setup-apps - Portable Apps aus GitHub-Releases, ohne Adminrechte' -Color Nav
    Write-Host ''
    foreach ($line in $lines) { Show-SafeColorText -Segments $line }
    Write-Host ''
    Show-SafeColorText -Text 'Alle Parameter stehen in der README und auf https://josy1024.github.io/setup-apps/' -Color Muted
}


if ($Help) { Show-Help; return }

# --- nur als Benutzer --------------------------------------------------------
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
if ($identity.IsSystem) {
    Show-SafeColorText 'setup-apps läuft nicht als SYSTEM: der Benutzer darf dieses Skript ändern und könnte damit SYSTEM werden.' -Color Error
    Write-Host 'Automatische Updates als Benutzer einrichten: Setup-Apps.ps1 -InstallTask'
    exit 1
}
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
$script:Elevated = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($script:Elevated -and -not $AllowElevated) {
    Show-SafeColorText 'Dieses Skript ist für Portable Apps und läuft nur als normaler Benutzer (nicht "Als Administrator").' -Color Error
    Write-Host 'Bitte in einem normalen Terminal starten (oder bewusst mit -AllowElevated).'
    exit 1
}
if ($script:Elevated) {
    Show-SafeColorText 'Erhöht gestartet (-AllowElevated): Startmenü-Verknüpfungen werden übersprungen,' -Color Action
    Show-SafeColorText 'sie würden im Profil des erhöhten Kontos landen statt beim Benutzer.' -Color Action
}

# --- Konfiguration -----------------------------------------------------------
# owner/repo, github.com-Link oder direkte URL -> URL der apps.csv
function Resolve-ListUrl([string]$value, [string]$branch = 'main') {
    if (-not $value) { return $null }
    $value = $value.Trim()
    if ($value -match '^[\w.-]+/[\w.-]+$') {
        return "https://raw.githubusercontent.com/$value/$branch/apps.csv"
    }
    if ($value -match '^https://github\.com/([\w.-]+)/([\w.-]+?)(\.git)?/?$') {
        return "https://raw.githubusercontent.com/$($Matches[1])/$($Matches[2])/$branch/apps.csv"
    }
    if ($value -match '^https://github\.com/([\w.-]+)/([\w.-]+)/blob/(.+)$') {
        return "https://raw.githubusercontent.com/$($Matches[1])/$($Matches[2])/$($Matches[3])"
    }
    return $value
}

# Standard-Zielordner: liegt das Skript in einem Git-Checkout, dessen Elternordner, sonst der Skriptordner
# Zielordner-Default: setup-apps wohnt in <AppDir>\setup-apps (flach) oder
# <AppDir>\setup-apps-<Version>, Apps kommen daneben in <AppDir>.
function Get-DefaultAppDirFromPath([string]$scriptDir, [bool]$hasGit) {
    $leaf = Split-Path -Leaf $scriptDir
    if ($hasGit -or $leaf -eq 'setup-apps' -or $leaf -match '^setup-apps-\d') {
        $parent = Split-Path -Parent $scriptDir
        if ($parent) { return $parent }
    }
    return $scriptDir
}

function Get-DefaultAppDir {
    return (Get-DefaultAppDirFromPath $ScriptDir (Test-Path (Join-Path $ScriptDir '.git')))
}

# --- Trennung: Programm / Settings / Cache, nie mischen ----------------------
# Programm: $ScriptDir (nur lesen, Selbst-Update tauscht Paketdateien)
# Settings: $env:APPDATA\setup-apps, alternativ <AppDir>\setup-apps-Config
#           (Shared-Config gewinnt, wenn sie existiert: elevated Task sieht
#           das Benutzer-AppData nicht). Override: SETUP_APPS_CONFIG_DIR.
# Cache:    <AppDir>\setup-apps-Cache (Listen-Cache, Downloads, Staging)
function Get-ConfigDirFromEnv([string]$override, [string]$appData, [string]$sharedDir, [bool]$appDataHasConfig, [bool]$sharedHasConfig) {
    if ($override) { return $override }
    if ($appData -and $appDataHasConfig) { return (Join-Path $appData 'setup-apps') }
    if ($sharedHasConfig) { return $sharedDir }
    if ($appData) { return (Join-Path $appData 'setup-apps') }
    return $sharedDir
}

$SharedConfigDir = Join-Path (Get-DefaultAppDir) 'setup-apps-Config'
$ConfigDir = Get-ConfigDirFromEnv $env:SETUP_APPS_CONFIG_DIR $env:APPDATA $SharedConfigDir `
    ([bool]($env:APPDATA -and (Test-Path (Join-Path $env:APPDATA 'setup-apps\setup-apps.config.json')))) `
    (Test-Path (Join-Path $SharedConfigDir 'setup-apps.config.json'))
$ConfigFile = Join-Path $ConfigDir 'setup-apps.config.json'

# Altlasten aus Programm-/App-Ordner einmalig in den Settings-Ordner kopieren
function Move-LegacySettings {
    $legacy = @(
        @{ Old = (Join-Path $ScriptDir 'setup-apps.config.json'); New = $ConfigFile }
        @{ Old = (Join-Path $ScriptDir 'apps.local.csv'); New = (Join-Path $ConfigDir 'apps.local.csv') }
    )
    foreach ($item in $legacy) {
        if ((Test-Path $item.Old) -and -not (Test-Path $item.New)) {
            New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
            Copy-Item $item.Old $item.New -Force
            Show-SafeColorText "Settings übernommen: $($item.New)" -Color Muted
        }
    }
}
Move-LegacySettings

# Schema-Version von Config/State: fehlend = 1 (alte Dateien), hoeher als
# bekannt = Warnung und nicht blind ueberschreiben (neueres setup-apps war da).
$script:SchemaVersion = 1
function Get-SchemaVersion($obj) {
    if ($obj -and $obj.PSObject.Properties['schema']) {
        $v = 0
        if ([int]::TryParse([string]$obj.schema, [ref]$v)) { return $v }
    }
    return 1
}
function Test-SchemaSupported([int]$version) { return ($version -le $script:SchemaVersion) }

# Backup + Selbstheilung fuer Config/State (1.10.0): Vor jedem Speichern liegt
# die letzte gueltige Fassung als .bak daneben, geschrieben wird atomar. Ist die
# Datei unlesbar (Abbruch, Platte voll), kommt sie aus dem .bak zurueck, die
# kaputte Fassung wird als .corrupt-<datum> weggelegt, nie geloescht. Ein .bak
# mit neuerem Schema wird nicht zurueckgespielt.
function Get-JsonFileObject([string]$path) {
    if (-not (Test-Path $path)) { return $null }
    $text = Get-Content $path -Raw
    if (-not $text -or -not $text.Trim()) { throw "leer: $path" }
    return ($text | ConvertFrom-Json)
}
function Save-FileBackup([string]$path) {
    if (-not (Test-Path $path)) { return $false }
    try {
        $obj = Get-JsonFileObject $path
        if (-not (Test-SchemaSupported (Get-SchemaVersion $obj))) { return $false }
        Write-SharedFile "$path.bak" (Get-Content $path -Raw)
        return $true
    } catch { return $false }
}
function Repair-JsonFileFromBackup([string]$path, [string]$label) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $corrupt = "$path.corrupt-$stamp"
    if (Test-Path $corrupt) { $corrupt = "$path.corrupt-$stamp-" + [guid]::NewGuid().ToString('N').Substring(0, 6) }
    try { Move-Item $path $corrupt -Force } catch { $corrupt = $path }
    $bak = "$path.bak"
    if (Test-Path $bak) {
        try {
            $obj = Get-JsonFileObject $bak
            if (-not (Test-SchemaSupported (Get-SchemaVersion $obj))) {
                Write-Warning "$label unlesbar, Backup hat neueres Schema $(Get-SchemaVersion $obj) und wird nicht zurueckgespielt. Kaputte Datei: $corrupt"
                return $null
            }
            Write-SharedFile $path (Get-Content $bak -Raw)
            Show-SafeColorText "$label war unlesbar und wurde aus dem Backup repariert ($bak). Kaputte Datei liegt als $corrupt daneben." -Color Action
            return $obj
        } catch { }
    }
    Write-Warning "$label unlesbar und kein gueltiges Backup vorhanden. Kaputte Datei: $corrupt"
    return $null
}

# Reparatur: Bis 1.9.0 schrieb Save-Config ohne -Depth, PowerShell schnitt
# GitFolders-Objekte auf "@{Name=...; Repo=...; Path=...; Branch=...}"-Strings
# ab. Solche Eintraege beim Laden zurueck in Objekte parsen, damit sie wieder
# auftauchen statt neu eingetragen werden zu muessen. Feldgrenzen sind
# Name=/Repo=/Path=/Branch=, ein Semikolon im Pfad bleibt so erhalten.
# Unparsbares bleibt unveraendert stehen (Warnung in Read-Config, kein Loeschen).
function Repair-GitFolderEntry($entry) {
    if ($entry -isnot [string]) { return $entry }
    $text = $entry.Trim()
    if (-not ($text.StartsWith('@{') -and $text.EndsWith('}'))) { return $entry }
    $inner = $text.Substring(2, $text.Length - 3)
    $fields = @{}
    $matches = [regex]::Matches($inner, '(?:^|;\s*)(Name|Repo|Path|Branch)=')
    if ($matches.Count -eq 0) { return $entry }
    for ($i = 0; $i -lt $matches.Count; $i++) {
        $start = $matches[$i].Index + $matches[$i].Length
        $end = if ($i + 1 -lt $matches.Count) { $matches[$i + 1].Index } else { $inner.Length }
        $fields[$matches[$i].Groups[1].Value] = $inner.Substring($start, $end - $start).Trim()
    }
    if (-not $fields['Repo'] -or -not $fields['Path']) { return $entry }
    return [pscustomobject]@{
        Name   = if ($fields['Name']) { $fields['Name'] } else { ($fields['Repo'] -split '/')[-1] }
        Repo   = $fields['Repo']
        Path   = $fields['Path']
        Branch = if ($fields['Branch']) { $fields['Branch'] } else { 'main' }
    }
}

function Read-Config {
    if (Test-Path $ConfigFile) {
        $cfg = $null
        try { $cfg = Get-JsonFileObject $ConfigFile }
        catch { $cfg = Repair-JsonFileFromBackup $ConfigFile 'Konfiguration' }
        if ($cfg) {
            if (-not (Test-SchemaSupported (Get-SchemaVersion $cfg))) {
                $script:ConfigSchemaTooNew = $true
                Write-Warning "Konfiguration hat Schema $(Get-SchemaVersion $cfg), dieses setup-apps kennt nur $script:SchemaVersion - wird nicht ueberschrieben: $ConfigFile"
            }
            if ($cfg -and $cfg.PSObject.Properties['GitFolders']) {
                $cfg.GitFolders = @($cfg.GitFolders | ForEach-Object {
                    $fixed = Repair-GitFolderEntry $_
                    if ($fixed -is [string] -and $fixed) {
                        Write-Warning "GitFolders-Eintrag in der Konfiguration nicht lesbar, bleibt erhalten: $fixed"
                    }
                    $fixed
                })
            }
            return $cfg
        }
    }
    return $null
}

function Save-Config([string]$appDir, [string]$listUrl, $customLists, $gitFolders) {
    $old = Read-Config
    if ($null -eq $customLists) {
        $customLists = if ($old -and $old.PSObject.Properties['CustomLists']) { @($old.CustomLists) } else { @() }
    }
    if ($null -eq $gitFolders) {
        $gitFolders = if ($old -and $old.PSObject.Properties['GitFolders']) { @($old.GitFolders) } else { @() }
    }
    # Unparsbare Alt-Eintraege (Strings) nicht beim Speichern verlieren
    if ($old -and $old.PSObject.Properties['GitFolders']) {
        foreach ($e in @($old.GitFolders)) {
            if ($e -is [string] -and $e -and @($gitFolders) -notcontains $e) { $gitFolders = @($gitFolders) + $e }
        }
    }
    if ($script:ConfigSchemaTooNew) { Write-Warning "Konfiguration nicht gespeichert (Schema zu neu): $ConfigFile"; return }
    New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
    [void](Save-FileBackup $ConfigFile)
    $jsonText = [pscustomobject]@{ schema = $script:SchemaVersion; AppDir = $appDir; ListUrl = $listUrl; CustomLists = @($customLists); GitFolders = @($gitFolders) } |
        ConvertTo-Json -Depth 5
    Write-SharedFile $ConfigFile $jsonText
    Show-SafeColorText "Gespeichert: $ConfigFile" -Color Muted
}

function Test-ListUrl([string]$url) {
    try {
        $text = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 15).Content
        return @($text | ConvertFrom-Csv | Where-Object { $_.Name }).Count
    } catch { return -1 }
}

# Erststart / -Configure: Online-Liste und Zielordner abfragen
function Invoke-FirstStart($cfg) {
    Write-Host ''
    Show-SafeColorText '== setup-apps einrichten ==' -Color Nav
    Write-Host ''
    $curUrl = if ($cfg -and $cfg.PSObject.Properties['ListUrl']) { $cfg.ListUrl } else { $DefaultListUrl }
    if (-not $curUrl) { $curUrl = 'lokal' }
    while ($true) {
        Write-Host 'Online-App-Liste: owner/repo, github.com-Link, URL zur CSV oder "lokal" (nur apps.csv hier)'
        $in = (Read-Host "  [Enter = $curUrl]").Trim()
        if (-not $in) { $in = $curUrl }
        if ($in -ieq 'lokal' -or $in -ieq 'local') { $url = ''; break }
        $url = Resolve-ListUrl $in
        $n = Test-ListUrl $url
        if ($n -gt 0) { Show-SafeColorText "  ok: $n Apps in $url" -Color Ok; break }
        Show-SafeColorText "  Nicht erreichbar oder leer: $url" -Color Error
        if ((Read-YesNo '  Trotzdem verwenden?')) { break }
    }
    $curDir = if ($cfg -and $cfg.AppDir) { $cfg.AppDir } else { Get-DefaultAppDir }
    Write-Host ''
    Write-Host 'Zielordner für die Apps:'
    $dir = (Read-Host "  [Enter = $curDir]").Trim()
    if (-not $dir) { $dir = $curDir }
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null; Write-Host "  angelegt: $dir" }
    Save-Config $dir $url
    return (Read-Config)
}

$config = Read-Config
if ($Interactive -and -not $script:Elevated -and ($Configure -or -not $config) -and -not ($AppDir -or $ListUrl -or $Repo -or $LocalOnly)) {
    $config = Invoke-FirstStart $config
}

# Parameter > Konfiguration > Standard
if (-not $AppDir) { $AppDir = if ($config -and $config.AppDir) { $config.AppDir } else { Get-DefaultAppDir } }
if ($Repo) { $ListUrl = Resolve-ListUrl $Repo $Branch }
elseif ($ListUrl) { $ListUrl = Resolve-ListUrl $ListUrl $Branch }
elseif ($config -and $config.PSObject.Properties['ListUrl']) { $ListUrl = $config.ListUrl }
else { $ListUrl = $DefaultListUrl }
if ($LocalOnly) { $ListUrl = '' }
$script:CustomLists = @()
if ($config -and $config.PSObject.Properties['CustomLists']) {
    $script:CustomLists = @($config.CustomLists | Where-Object { $_ })
}
$script:GitFolders = @()
if ($config -and $config.PSObject.Properties['GitFolders']) {
    $script:GitFolders = @($config.GitFolders | Where-Object { $_ -and $_.Repo -and $_.Path })
}
$script:CustomListInfo = @()
$script:CustomRunCache = @{}

if (-not (Test-Path $AppDir)) { New-Item -ItemType Directory -Path $AppDir | Out-Null }
$CacheDir     = Join-Path $AppDir 'setup-apps-Cache'
$LocalList    = Join-Path $ConfigDir 'apps.local.csv'
$ListCacheDir = Join-Path $CacheDir 'lists'
$StateFile    = Join-Path $ConfigDir 'apps.state.json'
$DownloadDir  = Join-Path $CacheDir 'downloads'
# Altlasten aus dem App-Ordner einmalig übernehmen (kopieren, nie löschen)
foreach ($legacy in @(
    @{ Old = (Join-Path $AppDir 'apps.local.csv'); New = $LocalList }
    @{ Old = (Join-Path $AppDir 'apps.state.json'); New = $StateFile }
)) {
    if ((Test-Path $legacy.Old) -and -not (Test-Path $legacy.New)) {
        New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
        Copy-Item $legacy.Old $legacy.New -Force
    }
}
$StartMenu   = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Portable Apps'
$script:ListSource = ''

# --- Hilfsfunktionen ---------------------------------------------------------
function Get-GitHubHeaders {
    $h = @{ 'User-Agent' = 'setup-apps'; 'Accept' = 'application/vnd.github+json' }
    if ($env:GITHUB_TOKEN) { $h['Authorization'] = "Bearer $($env:GITHUB_TOKEN)" }
    return $h
}
# Gemeinsam genutzte Dateien (Cache, Installationsstand): Menü und täglicher Task
# können gleichzeitig laufen. Jeder Lauf schreibt in eine eigene Temp-Datei und
# tauscht sie dann ein, so ist die Datei nie halb und keiner nimmt dem anderen etwas weg.
function Write-SharedFile([string]$path, [string]$text) {
    $tmp = "$path.tmp-" + [guid]::NewGuid().ToString('N')
    try {
        Set-Content -Path $tmp -Value $text -Encoding UTF8 -NoNewline
        for ($i = 1; ; $i++) {
            try {
                if ([IO.File]::Exists($path)) { [IO.File]::Replace($tmp, $path, [NullString]::Value) }
                else { [IO.File]::Move($tmp, $path) }
                return
            } catch { if ($i -ge 100) { throw }; Start-Sleep -Milliseconds (Get-Random -Minimum 10 -Maximum 50) }
        }
    } finally { if ([IO.File]::Exists($tmp)) { Remove-Item $tmp -Force -ErrorAction SilentlyContinue } }
}

# Lesen, ohne einen Schreiber zu blockieren. $null = Datei gibt es nicht.
function Read-SharedFile([string]$path) {
    $share = [IO.FileShare]'ReadWrite, Delete'
    for ($i = 1; ; $i++) {
        try {
            $stream = New-Object IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, $share)
            $reader = New-Object IO.StreamReader($stream, [Text.Encoding]::UTF8)
            try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
        } catch {
            # beim Eintauschen fehlt die Datei für einen Moment, darum auch dann kurz nachfassen
            if ($i -ge 5 -and -not [IO.File]::Exists($path)) { return $null }
            if ($i -ge 100) { throw }
            Start-Sleep -Milliseconds 10
        }
    }
}

# Lauf-Lock fuer aendernde Laeufe (1.10.0): Menue und Daily Task koennen
# gleichzeitig starten. Atomare Dateien verhindern halbe Dateien, aber keine
# doppelten Installs, Junction-Rennen oder doppelten git pull. Darum nimmt
# jeder aendernde Lauf (Install/Update/Git-Pull/Prune) ein Lock im Cache,
# reine Status-Laeufe (-List/-Help/-Check) bleiben frei, DryRun nimmt keines.
# Zweiter aendernder Lauf wartet kurz und meldet dann klar, wer laeuft.
# Stale Lock (PID tot oder aelter als 4h) wird mit Meldung uebernommen.
$script:RunLockWaitSeconds = 10
$script:RunLockHeld = $false
function Get-RunLockPath { return (Join-Path $CacheDir 'run.lock.json') }
function Get-RunLockDecision($lockInfo, [bool]$pidAlive, [datetime]$now) {
    if (-not $lockInfo) { return 'free' }
    if ([int]$lockInfo.Pid -eq -1) { return 'active' }
    if (-not $lockInfo.Pid) { return 'stale' }
    if ([int]$lockInfo.Pid -eq $PID) { return 'own' }
    if (-not $pidAlive) { return 'stale' }
    $started = [datetime]::MinValue
    if (-not [datetime]::TryParse([string]$lockInfo.Started, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$started)) { return 'stale' }
    if (($now - $started).TotalHours -gt 4) { return 'stale' }
    return 'active'
}
function Read-RunLock {
    $path = Get-RunLockPath
    if (-not (Test-Path $path)) { return $null }
    try { return (Get-Content $path -Raw | ConvertFrom-Json) }
    catch {
        # Gerade erst angelegt und noch leer = anderer Lauf startet, nicht stale.
        # Alt und unlesbar = Rest eines Absturzes, darf uebernommen werden.
        $age = ((Get-Date) - (Get-Item $path).LastWriteTime).TotalSeconds
        if ($age -lt 10) { return [pscustomobject]@{ Pid = -1; Mode = 'startet gerade'; Started = '' } }
        return [pscustomobject]@{ Pid = 0; Mode = 'unlesbar'; Started = '' }
    }
}
function Enter-RunLock([string]$mode) {
    if ($DryRun) { return $true }
    if ($script:RunLockHeld) { return $true }
    New-Item -ItemType Directory -Path $CacheDir -Force | Out-Null
    $path = Get-RunLockPath
    $deadline = (Get-Date).AddSeconds($script:RunLockWaitSeconds)
    while ($true) {
        $info = Read-RunLock
        $alive = $false
        if ($info -and $info.Pid) { $alive = [bool](Get-Process -Id ([int]$info.Pid) -ErrorAction SilentlyContinue) }
        $decision = Get-RunLockDecision $info $alive (Get-Date)
        if ($decision -eq 'own') { $script:RunLockHeld = $true; return $true }
        if ($decision -in 'free', 'stale') {
            if ($decision -eq 'stale') {
                Show-SafeColorText "Altes Lauf-Lock uebernommen (PID $($info.Pid), Modus $($info.Mode), seit $($info.Started) - Prozess laeuft nicht mehr)." -Color Action
            }
            $mine = [pscustomobject]@{ Pid = $PID; Started = (Get-Date).ToString('o'); Mode = $mode }
            try {
                $stream = New-Object IO.FileStream($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
                try {
                    $bytes = [Text.Encoding]::UTF8.GetBytes(($mine | ConvertTo-Json))
                    $stream.Write($bytes, 0, $bytes.Length)
                } finally { $stream.Dispose() }
                $script:RunLockHeld = $true
                return $true
            } catch {
                if ($decision -eq 'stale') { Remove-Item $path -Force -ErrorAction SilentlyContinue; continue }
                # anderer Lauf war schneller, unten warten/melden
            }
        }
        if ((Get-Date) -ge $deadline) {
            Show-SafeColorText "Ein anderer setup-apps-Lauf aendert gerade etwas (PID $($info.Pid), Modus $($info.Mode), seit $($info.Started)). Nichts doppelt gestartet, bitte spaeter erneut versuchen." -Color Error
            return $false
        }
        Start-Sleep -Milliseconds 500
    }
}
function Exit-RunLock {
    if (-not $script:RunLockHeld) { return }
    $script:RunLockHeld = $false
    if ($DryRun) { return }
    $info = Read-RunLock
    if ($info -and [int]$info.Pid -eq $PID) { Remove-Item (Get-RunLockPath) -Force -ErrorAction SilentlyContinue }
}
function Invoke-WithRunLock([string]$mode, [scriptblock]$action) {
    if (-not (Enter-RunLock $mode)) { return $false }
    try { return (& $action) } finally { Exit-RunLock }
}

# GitHub-API mit Cache: ETag (304 kostet kein Rate-Limit), 15 min frisch,
# bei Fehler/Rate-Limit gilt die letzte gute Kopie statt Abbruch.
function Get-ApiCacheName([string]$uri) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $bytes = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($uri)) } finally { $sha.Dispose() }
    return (([BitConverter]::ToString($bytes) -replace '-', '').ToLower() + '.json')
}

# $fetched ohne Typ: pwsh 7 macht beim JSON-Lesen aus dem Text ein [datetime]. Als
# [string] käme 01/05/2027 an, und deutsches Windows liest daraus den 1. Mai.
function Test-CacheFresh($fetched, [datetime]$now, [int]$ttlMinutes = 15) {
    $t = [datetime]::MinValue
    if ($fetched -is [datetime]) { $t = $fetched }
    elseif (-not [datetime]::TryParse([string]$fetched, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$t)) { return $false }
    $age = ($now - $t).TotalMinutes
    return ($age -ge 0 -and $age -lt $ttlMinutes)   # Zukunft (Uhr verstellt) = abgelaufen
}

function Invoke-GitHubApi([string]$uri) {
    $dir = Join-Path $CacheDir 'api'
    $file = Join-Path $dir (Get-ApiCacheName $uri)
    $cached = $null
    if (Test-Path $file) {
        try { $cached = Read-SharedFile $file | ConvertFrom-Json } catch { $cached = $null }
    }
    if ($cached -and (Test-CacheFresh $cached.Fetched (Get-Date))) {
        return ($cached.Body | ConvertFrom-Json)
    }
    $headers = Get-GitHubHeaders
    if ($cached -and $cached.ETag) { $headers['If-None-Match'] = $cached.ETag }
    try {
        $resp = Invoke-WebRequest -Uri $uri -Headers $headers -UseBasicParsing -TimeoutSec 30
        $etag = $null
        if ($resp.Headers -and $resp.Headers['ETag']) { $etag = @($resp.Headers['ETag'])[0] }
        $entry = [pscustomobject]@{ Uri = $uri; ETag = $etag; Fetched = (Get-Date).ToString('s'); Body = $resp.Content }
        # die Antwort ist da: ein nicht schreibbarer Cache macht daraus keinen Fehler
        try {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            Write-SharedFile $file ($entry | ConvertTo-Json -Depth 3)
        } catch { }
        return ($resp.Content | ConvertFrom-Json)
    } catch {
        $status = $null
        try { $status = [int]$_.Exception.Response.StatusCode } catch { }
        if ($status -eq 304 -and $cached) {
            $cached.Fetched = (Get-Date).ToString('s')
            try { Write-SharedFile $file ($cached | ConvertTo-Json -Depth 3) } catch { }
            return ($cached.Body | ConvertFrom-Json)
        }
        if ($cached) {
            Show-SafeColorText "GitHub-API nicht erreichbar ($($_.Exception.Message)), nutze Cache von $($cached.Fetched)." -Color Warn
            return ($cached.Body | ConvertFrom-Json)
        }
        if ($status -eq 403) { throw 'GitHub-Rate-Limit erreicht (60/Stunde ohne Token). GITHUB_TOKEN setzen oder später erneut versuchen.' }
        throw
    }
}


function Add-CsvApps($apps, $rows, [string]$sourceLabel) {
    $n = 0
    foreach ($a in $rows) {
        if ($a.Name -and -not ([string]$a.Name).StartsWith('#')) {
            if ($sourceLabel) { $a | Add-Member -NotePropertyName SourceList -NotePropertyValue $sourceLabel -Force }
            $apps[$a.Name] = $a; $n++
        }
    }
    return $n
}

# CSV-Text tolerant lesen: BOM, kaputte/leere Zeilen und fehlende optionale
# Spalten werden repariert bzw. übersprungen statt den Lauf abzubrechen.
function ConvertTo-AppRows([string]$text) {
    if (-not $text -or -not $text.Trim()) { return @() }
    $text = $text.TrimStart([char]0xFEFF)
    try { $rows = @($text | ConvertFrom-Csv) } catch { return @() }
    $out = @()
    foreach ($r in $rows) {
        if (-not $r.PSObject.Properties['Name'] -or -not ([string]$r.Name).Trim()) { continue }
        if (([string]$r.Name).Trim().StartsWith('#')) { continue }
        if (-not $r.PSObject.Properties['Source'] -or -not ([string]$r.Source).Trim()) { continue }
        foreach ($col in 'Type','AssetPattern','Channel','TagFilter','Exe','Description') {
            if (-not $r.PSObject.Properties[$col] -or $null -eq $r.$col) {
                $r | Add-Member -NotePropertyName $col -NotePropertyValue '' -Force
            }
        }
        if (-not ([string]$r.Type).Trim()) { $r.Type = 'github' }
        if (-not ([string]$r.Channel).Trim()) { $r.Channel = 'stable' }
        $r.Name = ([string]$r.Name).Trim()
        $out += $r
    }
    return $out
}

function Get-ListCacheBase([string]$url) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($url)) | ForEach-Object { $_.ToString('x2') }) -join '' }
    finally { $sha.Dispose() }
    return (Join-Path $ListCacheDir ("custom-" + $hash.Substring(0, 16)))
}

# Letzte gute Kopie atomisch cachen (Temp-Datei + Move), nie halb geschrieben.
function Save-ListCache([string]$url, [string]$text, [int]$count) {
    try {
        if (-not (Test-Path $ListCacheDir)) { New-Item -ItemType Directory -Path $ListCacheDir -Force | Out-Null }
        $base = Get-ListCacheBase $url
        Write-SharedFile "$base.csv" $text
        Write-SharedFile "$base.json" ([pscustomobject]@{ Url = $url; Fetched = (Get-Date).ToString('o'); Count = $count } | ConvertTo-Json)
    } catch { Show-SafeColorText "  Cache nicht schreibbar ($url): $($_.Exception.Message)" -Color Action }
}

function Read-ListCache([string]$url) {
    $base = Get-ListCacheBase $url
    if (-not (Test-Path "$base.csv")) { return $null }
    try { $rows = @(ConvertTo-AppRows (Read-SharedFile "$base.csv")) } catch { $rows = @() }
    if ($rows.Count -eq 0) {
        # kaputte Cache-Kopie verwerfen, nächste erfolgreiche Abfrage baut sie neu
        Remove-Item "$base.csv", "$base.json" -Force -ErrorAction SilentlyContinue
        return $null
    }
    $fetched = $null
    try {
        $meta = Get-Content "$base.json" -Raw | ConvertFrom-Json
        if ($meta.Fetched) { $fetched = [datetime]$meta.Fetched }
    } catch { }
    if (-not $fetched) { $fetched = (Get-Item "$base.csv").LastWriteTime }
    return [pscustomobject]@{ Rows = $rows; Fetched = $fetched }
}

# Eine eigene Webliste holen: frisch, sonst letzte gute Cache-Kopie, sonst leer.
# Ein Abruf ohne gültige Apps ersetzt nie eine gute Kopie.
function Get-CustomList([string]$url) {
    if ($script:CustomRunCache.ContainsKey($url)) { return $script:CustomRunCache[$url] }
    $result = $null
    if (-not $LocalOnly) {
        try {
            $text = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 10).Content
            $rows = @(ConvertTo-AppRows $text)
            if ($rows.Count -gt 0) {
                Save-ListCache $url $text $rows.Count
                $result = [pscustomobject]@{ Url = $url; Rows = $rows; FromCache = $false; Fetched = (Get-Date) }
            }
        } catch { }
    }
    if (-not $result) {
        $cache = Read-ListCache $url
        if ($cache) {
            $result = [pscustomobject]@{ Url = $url; Rows = @($cache.Rows); FromCache = $true; Fetched = $cache.Fetched }
        } else {
            $result = [pscustomobject]@{ Url = $url; Rows = @(); FromCache = $false; Fetched = $null }
        }
    }
    $script:CustomRunCache[$url] = $result
    return $result
}

function Write-ListInfo {
    Show-SafeColorText "Liste: $script:ListSource" -Color Muted
    if ($ListUrl) { Show-SafeColorText "  Online: $ListUrl" -Color Muted }
    foreach ($info in $script:CustomListInfo) {
        $line = "  Custom: $($info.Url) ($($info.Rows.Count)"
        if ($info.FromCache -and $info.Fetched) { $line += ", Cache $($info.Fetched.ToString('dd.MM. HH:mm'))" }
        elseif ($info.Rows.Count -eq 0) { $line += ', nicht erreichbar, kein Cache' }
        Show-SafeColorText ($line + ')') -Color Muted
    }
}

# Eigene Webliste aufnehmen (Menü [3] > [2] / -AddList): erst prüfen, dann speichern.
function Add-CustomList([string]$value) {
    $url = Resolve-ListUrl $value $Branch
    if (-not $url) { Show-SafeColorText 'Kein Link angegeben.' -Color Action; return $false }
    if ($script:CustomLists -contains $url) {
        Show-SafeColorText "Bereits aufgenommen: $url" -Color Action; return $false
    }
    $info = Get-CustomList $url
    if ($info.Rows.Count -eq 0) {
        Show-SafeColorText "Nicht erreichbar oder keine gültigen Apps: $url (nicht aufgenommen)" -Color Error
        return $false
    }
    $script:CustomLists = @($script:CustomLists) + $url
    $cfgUrl = if ($config -and $config.PSObject.Properties['ListUrl']) { $config.ListUrl } else { $ListUrl }
    Save-Config $AppDir $cfgUrl $script:CustomLists
    Show-SafeColorText "Eigene Webliste aufgenommen: $url ($($info.Rows.Count) Apps)" -Color Ok
    return $true
}

function Import-AppList {
    $apps = [ordered]@{}
    $src = @()
    # Eigene Weblisten zuerst aktualisieren (robust gecacht), dann Hauptliste.
    $custom = @()
    $script:CustomListInfo = @()
    $i = 0
    foreach ($url in $script:CustomLists) {
        $i++
        $info = Get-CustomList $url
        $label = if ($i -eq 1) { 'custom' } else { "custom$i" }
        $info | Add-Member -NotePropertyName Label -NotePropertyValue $label -Force
        $custom += $info
        $script:CustomListInfo += $info
    }
    $online = $false
    if ($ListUrl) {
        try {
            $text = (Invoke-WebRequest -Uri $ListUrl -UseBasicParsing -TimeoutSec 15).Content
            $n = Add-CsvApps $apps @(ConvertTo-AppRows $text) 'online'
            if ($n -gt 0) { $online = $true; $src += "online ($n)" }
        } catch {
            Show-SafeColorText "Online-Liste nicht erreichbar: $ListUrl" -Color Action
        }
    }
    if (-not $online -and (Test-Path $RepoList)) {
        $n = Add-CsvApps $apps @(ConvertTo-AppRows (Get-Content $RepoList -Raw)) 'apps.csv'
        $src += "apps.csv ($n)"
    }
    # Custom gewinnt gegen die Hauptliste, apps.local.csv gewinnt gegen alle.
    foreach ($info in $custom) {
        $n = Add-CsvApps $apps $info.Rows $info.Label
        $part = "$($info.Label) ($n"
        if ($info.FromCache -and $info.Fetched) { $part += ", Cache $($info.Fetched.ToString('dd.MM. HH:mm'))" }
        $src += ($part + ')')
    }
    if (Test-Path $LocalList) {
        $n = Add-CsvApps $apps @(ConvertTo-AppRows (Get-Content $LocalList -Raw)) 'lokal'
        $src += "apps.local.csv ($n)"
    }
    if ($apps.Count -eq 0) { throw "Keine App-Liste gefunden (online: $ListUrl, $RepoList, $LocalList)." }
    $script:ListSource = $src -join ' + '
    return @($apps.Values)
}

# Paket-Asset eines Releases: setup-apps-<Version>.zip
function Select-PackageAsset($assets) {
    return @($assets | Where-Object { $_.name -match '^setup-apps-.*\.zip$' } | Select-Object -First 1)[0]
}

# Selbst aktualisieren: im Git-Checkout per git pull, sonst neuestes
# Release-Paket (ZIP) herunterladen und die Skriptdateien ersetzen.
# setup-apps.config.json bleibt immer erhalten.
# --- Selbst-Update: wie andere Apps in der CSV, aber gestaged + Neustart -----
# setup-apps steht als Zeile in apps.csv und erscheint in der Status-Tabelle.
# Installiert wird nie ins laufende Skript: Download/Entpacken geht in einen
# Staging-Ordner (im Menü als Hintergrund-Job, non-blocking), ein abgesetzter
# Updater wartet auf das Prozessende, tauscht die Dateien und startet neu.
$script:SelfJob = $null
$script:SelfStaged = $null
$script:SelfError = $null
$script:SelfPrompted = $null

# Laeuft setup-apps aus setup-apps-<version>, ist das Update-Ziel der
# flache setup-apps-Ordner daneben, nicht der Versionsordner selbst.
function Get-SelfInstallDir([string]$scriptDir) {
    $leaf = Split-Path $scriptDir -Leaf
    if ($leaf -match '^setup-apps-\d') { return (Join-Path (Split-Path $scriptDir -Parent) 'setup-apps') }
    return $scriptDir
}

function Write-SelfLog([string]$text) {
    try {
        $dir = if ($CacheDir) { $CacheDir } else { Join-Path $AppDir 'setup-apps-Cache' }
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        Add-Content -Path (Join-Path $dir 'self-update.log') -Value "$(Get-Date -Format s) $text" -Encoding UTF8
    } catch { }
}

function Test-SelfApp($app) {
    return ($app -and $app.Name -eq 'setup-apps' -and $app.Source -eq 'josy1024/setup-apps')
}

function Get-SelfStagingDir([string]$version) {
    $base = if ($CacheDir) { $CacheDir } elseif ($AppDir) { Join-Path $AppDir 'setup-apps-Cache' } else { Join-Path (Get-DefaultAppDir) 'setup-apps-Cache' }
    return (Join-Path $base "staging\setup-apps-$version")
}

# Updater-Skript als Text, damit es testbar ist und ohne laufendes Skript geht.
# Nur ASCII darin: powershell.exe liest die Datei ohne BOM sonst falsch.
# Klappt etwas nicht, bleibt der alte Stand samt geladenem Paket, der Grund
# steht im Log und in $Pending, der nächste Start zeigt ihn an.
function Get-SelfUpdaterScript {
    return @'
param([int]$WaitPid, [string]$Source, [string]$Target, [switch]$Restart, [string]$Log, [string]$Pending)
$ErrorActionPreference = 'Stop'
function Log([string]$t) { if ($Log) { try { Add-Content -Path $Log -Value "$(Get-Date -Format s) $t" -Encoding UTF8 } catch { } } }
Log "Updater startet, Ziel $Target"
$deadline = (Get-Date).AddSeconds(120)
while ((Get-Date) -lt $deadline) {
    if (-not (Get-Process -Id $WaitPid -ErrorAction SilentlyContinue)) { break }
    Start-Sleep -Milliseconds 250
}
# Gesperrte Dateien (Virenscanner, Editor, Sync) werden oft gleich wieder frei
function Copy-Retry([string]$from, [string]$to) {
    for ($i = 1; ; $i++) {
        try { Copy-Item $from -Destination $to -Force; return }
        catch { if ($i -ge 20) { throw }; Start-Sleep -Milliseconds 500 }
    }
}
# Immer nur ein Updater tauscht Dateien, ein zweiter wartet hier. Die Sperre
# loest sich mit dem Prozess, auch nach einem Absturz.
function Enter-ApplyLock {
    $dir = Split-Path $Source -Parent
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $until = (Get-Date).AddSeconds(120)
    while ($true) {
        try { return [IO.File]::Open((Join-Path $dir 'apply.lock'), 'OpenOrCreate', 'ReadWrite', 'None') }
        catch { if ((Get-Date) -ge $until) { throw }; Start-Sleep -Milliseconds 250 }
    }
}
function Get-InstalledVersion {
    $file = Join-Path $Target 'Setup-Apps.ps1'
    if ((Test-Path $file) -and (Get-Content $file -Raw) -match "(?m)^\`$script:Version\s*=\s*'([^']+)'") { return $Matches[1] }
}
$wanted = (Split-Path $Source -Leaf) -replace '^setup-apps-', ''
$backup = "$Source.alt"
$touched = @()
$lock = $null
try {
    $lock = Enter-ApplyLock
    $names = @('Setup-Apps.ps1', 'Setup-Apps.cmd', 'install.ps1', 'apps.csv', 'README.md', 'LICENSE' | Where-Object { Test-Path (Join-Path $Source $_) })
    if ($names -notcontains 'Setup-Apps.ps1' -and (Get-InstalledVersion) -eq $wanted) {
        # Ein anderer Updater war schneller und hat das Paket schon aufgeraeumt
        Log "Version $wanted ist schon installiert, nichts zu tun."
    } else {
        if ($names -notcontains 'Setup-Apps.ps1') { throw "Setup-Apps.ps1 fehlt im Paket $Source" }
        New-Item -ItemType Directory -Path $Target -Force | Out-Null
        $probe = Join-Path $Target ('schreibtest-' + [guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllText($probe, 'x')
        Remove-Item $probe -Force
        if (Test-Path $backup) { Remove-Item $backup -Recurse -Force }
        New-Item -ItemType Directory -Path $backup -Force | Out-Null
        foreach ($name in $names) {
            $old = Join-Path $Target $name
            if (Test-Path $old) { Copy-Retry $old (Join-Path $backup $name) }
        }
        foreach ($name in $names) {
            $touched += $name
            Copy-Retry (Join-Path $Source $name) (Join-Path $Target $name)
        }
        Log 'Paket angewendet.'
        if ($Pending) { Remove-Item $Pending -Force -ErrorAction SilentlyContinue }
        Remove-Item $Source, $backup -Recurse -Force -ErrorAction SilentlyContinue
    }
} catch {
    $reason = $_.Exception.Message
    $restored = $true
    foreach ($name in $touched) {
        $old = Join-Path $backup $name
        $now = Join-Path $Target $name
        try {
            if (-not (Test-Path $old)) { if (Test-Path $now) { Remove-Item $now -Force } }
            elseif (-not (Test-Path $now) -or (Get-FileHash $old).Hash -ne (Get-FileHash $now).Hash) { Copy-Retry $old $now }
        } catch { $restored = $false; Log "Nicht wiederhergestellt: $name ($($_.Exception.Message))" }
    }
    # ohne Sperre gehoert die Sicherung einem anderen Updater
    if (-not $lock) { $reason = "Keine Sperre bekommen, laeuft noch ein Updater? $reason" }
    elseif ($restored) { Remove-Item $backup -Recurse -Force -ErrorAction SilentlyContinue }
    else { $reason += " Alter Stand unvollstaendig, Sicherung: $backup" }
    Log "FEHLER, Update nicht angewendet: $reason"
    if ($Pending) {
        try {
            # Erste Zeile ist immer die Version, auch wenn ein anderer Updater die Datei schon geloescht hat
            if (-not (Test-Path $Pending)) { Set-Content -Path $Pending -Value $wanted -Encoding UTF8 }
            Add-Content -Path $Pending -Value $reason -Encoding UTF8
        } catch { }
    }
} finally { if ($lock) { $lock.Dispose() } }
if ($Restart) { Start-Process (Join-Path $Target 'Setup-Apps.cmd') }
Remove-Item $PSCommandPath -Force -ErrorAction SilentlyContinue
'@
}

# Paket laden, SHA prüfen, ins Staging entpacken. Gibt Staging-Ordner zurück.
function Stage-SelfUpdate($latest) {
    $staging = Get-SelfStagingDir $latest.Version
    if (Test-Path (Join-Path $staging 'Setup-Apps.ps1')) { return $staging }
    $tmp = Join-Path $env:TEMP ("setup-apps-update-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    try {
        $zip = Join-Path $tmp $latest.File
        Invoke-WebRequest -Uri $latest.Url -OutFile $zip -UseBasicParsing -TimeoutSec 300 -Headers (Get-GitHubHeaders)
        if ($latest.Sha256) {
            $hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
            if ($hash -ne $latest.Sha256.ToLower()) { throw 'SHA256 stimmt nicht, Update abgebrochen.' }
        }
        Expand-Archive -Path $zip -DestinationPath $tmp -Force
        $src = $tmp
        if (-not (Test-Path (Join-Path $src 'Setup-Apps.ps1'))) {
            $inner = Get-ChildItem $tmp -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'Setup-Apps.ps1') } | Select-Object -First 1
            if (-not $inner) { throw 'Setup-Apps.ps1 im Paket nicht gefunden.' }
            $src = $inner.FullName
        }
        New-Item -ItemType Directory -Path $staging -Force | Out-Null
        Get-ChildItem $src | ForEach-Object { Copy-Item $_.FullName -Destination $staging -Recurse -Force }
        return $staging
    } finally {
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# Abgesetzten Updater starten; er wartet auf unser Prozessende.
function Start-SelfApply([string]$staging, [bool]$restart) {
    # Nicht nach %TEMP%: Gruppenrichtlinien sperren dort oft Skripte, der Updater käme nie zum Zug.
    $logDir = if ($CacheDir) { $CacheDir } else { Join-Path $AppDir 'setup-apps-Cache' }
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null
    $updater = Join-Path $logDir ("setup-apps-apply-" + [guid]::NewGuid().ToString('N') + '.ps1')
    Set-Content -Path $updater -Value (Get-SelfUpdaterScript) -Encoding UTF8
    $target = Get-SelfInstallDir $ScriptDir
    $log = Join-Path $logDir 'self-update.log'
    # Bleibt liegen, wenn der Updater nicht starten darf oder scheitert (Show-PendingSelfUpdate)
    $pending = Join-Path $logDir 'self-update.pending'
    Set-Content -Path $pending -Value ((Split-Path $staging -Leaf) -replace '^setup-apps-', '') -Encoding UTF8
    Write-SelfLog "Wende Update an: $staging -> $target (Neustart: $restart)"
    $args = "-NoProfile -ExecutionPolicy Bypass -File `"$updater`" -WaitPid $PID -Source `"$staging`" -Target `"$target`" -Log `"$log`" -Pending `"$pending`""
    if ($restart) { $args += ' -Restart' }
    Start-Process powershell.exe -ArgumentList $args -WindowStyle Hidden
}

# Letztes Selbst-Update nicht angekommen? Grund anzeigen, im Menü über $script:SelfError.
function Show-PendingSelfUpdate {
    $pending = Join-Path $CacheDir 'self-update.pending'
    if (-not (Test-Path $pending)) { return }
    try {
        $age = (Get-Date) - (Get-Item $pending).LastWriteTime
        $lines = @(Get-Content $pending -Encoding UTF8 | Where-Object { $_ })
    } catch { return }
    if ($lines.Count -eq 0 -or (Compare-Version $lines[0] $script:Version) -le 0) {
        if (-not $DryRun) { Remove-Item $pending -Force -ErrorAction SilentlyContinue }
        return
    }
    $reason = ($lines | Select-Object -Skip 1) -join ' '
    if (-not $reason) {
        # Updater wartet bis zu 2 Minuten auf das Prozessende, so lange ist nichts verloren
        if ($age.TotalMinutes -lt 3) { return }
        $reason = 'Updater ist nicht gelaufen, vielleicht sperrt eine Gruppenrichtlinie Skripte in setup-apps-Cache.'
    }
    $script:SelfError = "$($lines[0]) nicht angewendet. $reason"
    if (-not $Interactive) { Show-SafeColorText "Letztes Selbst-Update fehlgeschlagen: $script:SelfError" -Color Error }
}

# Hintergrund-Job: neuestes Release laden und stagen, Menü bleibt bedienbar.
function Start-SelfUpdateJob {
    if ($script:SelfJob -and $script:SelfJob.State -eq 'Running') { return }
    if ($DryRun) { Show-SafeColorText '[DryRun] würde das setup-apps-Update laden.' -Color Muted; return }
    if (Test-Path (Join-Path $ScriptDir '.git')) { Invoke-SelfUpdate; return }
    $appDir = $CacheDir; $scriptDir = $ScriptDir
    $script:SelfJob = Start-Job -ScriptBlock {
        param($appDir, $scriptDir)
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $headers = @{ 'User-Agent' = 'setup-apps' }
        $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/josy1024/setup-apps/releases/latest' -Headers $headers -TimeoutSec 30
        $asset = $rel.assets | Where-Object { $_.name -match '^setup-apps-.*\.zip$' } | Select-Object -First 1
        if (-not $asset) { throw 'Kein setup-apps-*.zip im neuesten Release.' }
        $version = $rel.tag_name -replace '^v', ''
        $base = if ($appDir) { $appDir } else { Join-Path $scriptDir '..\setup-apps-Cache' }
        $staging = Join-Path $base "staging\setup-apps-$version"
        if (-not (Test-Path (Join-Path $staging 'Setup-Apps.ps1'))) {
            $tmp = Join-Path $env:TEMP ("setup-apps-update-" + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $tmp -Force | Out-Null
            try {
                $zip = Join-Path $tmp $asset.name
                Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing -TimeoutSec 300 -Headers $headers
                if ($asset.PSObject.Properties['digest'] -and $asset.digest -like 'sha256:*') {
                    $hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
                    if ($hash -ne $asset.digest.Substring(7).ToLower()) { throw 'SHA256 stimmt nicht, Update abgebrochen.' }
                }
                Expand-Archive -Path $zip -DestinationPath $tmp -Force
                New-Item -ItemType Directory -Path $staging -Force | Out-Null
                Get-ChildItem $tmp | Where-Object { $_.Name -ne $asset.name } |
                    ForEach-Object { Copy-Item $_.FullName -Destination $staging -Recurse -Force }
            } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
        }
        [pscustomobject]@{ Version = $version; Staging = $staging }
    } -ArgumentList $appDir, $scriptDir
    $script:SelfError = $null
    Write-SelfLog 'Self-Update-Job gestartet.'
    Show-SafeColorText 'setup-apps-Update wird im Hintergrund geladen, Menü bleibt bedienbar.' -Color Muted
}

# Job-Ergebnis abholen, wenn fertig. true = Update bereit zum Neustart.
function Receive-SelfUpdateJob {
    if (-not $script:SelfJob) { return $false }
    if ($script:SelfJob.State -eq 'Running') { return $false }
    $job = $script:SelfJob; $script:SelfJob = $null
    try {
        $result = Receive-Job $job -ErrorAction Stop | Select-Object -Last 1
        if ($result -and (Compare-Version $result.Version $script:Version) -gt 0) {
            $script:SelfStaged = $result
            return $true
        }
        Show-SafeColorText "setup-apps $script:Version ist aktuell." -Color Ok
    } catch {
        $script:SelfError = $_.Exception.Message
        Write-SelfLog "Selbst-Update-Job fehlgeschlagen: $script:SelfError"
        Show-SafeColorText "Selbst-Update fehlgeschlagen: $script:SelfError (Log: setup-apps-Cache\self-update.log)" -Color Error
    } finally { Remove-Job $job -Force -ErrorAction SilentlyContinue }
    return $false
}

# Git-Checkout: nur per git pull, nie das Paket über lokale Änderungen kopieren.
function Update-GitCheckout {
    $git = Get-Command git -ErrorAction SilentlyContinue
    if (-not $git) { throw "git fehlt, der Checkout $ScriptDir wird nicht angefasst." }
    & $git.Source -C $ScriptDir pull --ff-only | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "git pull in $ScriptDir fehlgeschlagen (Exitcode $LASTEXITCODE)." }
    Show-SafeColorText 'Skript aktualisiert. Bitte neu starten, damit Änderungen greifen.' -Color Ok
}

# Setzt $script:SelfFailed, damit -SelfUpdate mit Exitcode 2 enden kann.
function Invoke-SelfUpdate {
    $script:SelfFailed = $false
    if (Test-Path (Join-Path $ScriptDir '.git')) {
        if ($DryRun) { Show-SafeColorText "[DryRun] würde git pull in $ScriptDir machen." -Color Muted; return }
        try { Update-GitCheckout }
        catch {
            $script:SelfFailed = $true
            Show-SafeColorText "Selbst-Update fehlgeschlagen: $($_.Exception.Message)" -Color Error
        }
        return
    }
    Show-SafeColorText 'Suche neuestes setup-apps-Paket ...' -Color Muted
    try {
        $rel = Invoke-GitHubApi 'https://api.github.com/repos/josy1024/setup-apps/releases/latest'
        $asset = Select-PackageAsset $rel.assets
        if (-not $asset) { throw 'Kein setup-apps-*.zip im neuesten Release.' }
        $version = $rel.tag_name -replace '^v', ''
        if ((Compare-Version $version $script:Version) -le 0) {
            Show-SafeColorText "setup-apps $script:Version ist aktuell." -Color Ok
            return
        }
        if ($DryRun) { Show-SafeColorText "[DryRun] würde setup-apps $version laden und anwenden." -Color Muted; return }
        $sha = $null
        if ($asset.PSObject.Properties['digest'] -and $asset.digest -like 'sha256:*') { $sha = $asset.digest.Substring(7) }
        $latest = [pscustomobject]@{ Version = $version; Url = $asset.browser_download_url; File = $asset.name; Sha256 = $sha }
        $staging = Stage-SelfUpdate $latest
        $script:SelfStaged = [pscustomobject]@{ Version = $version; Staging = $staging }
        Show-SafeColorText "setup-apps $version bereit im Staging." -Color Ok
        if ($Interactive -or -not $script:Elevated) {
            if ((Read-YesNo 'Jetzt neu starten und Update anwenden?')) {
                Start-SelfApply $staging $true
                $script:MenuExit = $true
                Show-SafeColorText 'Neustart läuft ...' -Color Nav
                return
            }
        }
        Start-SelfApply $staging $false
        Show-SafeColorText "Update wird nach Prozessende angewendet, nächster Lauf ist $version." -Color Muted
    } catch {
        $script:SelfFailed = $true
        Show-SafeColorText "Selbst-Update fehlgeschlagen: $($_.Exception.Message)" -Color Error
        Write-Host 'Manuell: irm https://raw.githubusercontent.com/josy1024/setup-apps/main/install.ps1 | iex'
    }
}


function Get-State {
    $text = Read-SharedFile $StateFile
    if ($null -ne $text) {
        try { $obj = $text | ConvertFrom-Json }
        catch {
            # halb geschrieben (Reboot, Platte voll): aus dem .bak reparieren.
            # Ohne gueltiges Backup leer weiter, Get-Installed erkennt die
            # installierten Versionen dann an den Ordnernamen.
            $obj = Repair-JsonFileFromBackup $StateFile 'Installationsstand'
            if (-not $obj) { return @{} }
        }
        if (-not (Test-SchemaSupported (Get-SchemaVersion $obj))) {
            $script:StateSchemaTooNew = $true
            Write-Warning "Installationsstand hat Schema $(Get-SchemaVersion $obj), dieses setup-apps kennt nur $script:SchemaVersion - wird nicht ueberschrieben: $StateFile"
        }
        $ht = @{}
        foreach ($p in $obj.PSObject.Properties) { $ht[$p.Name] = $p.Value }
        return $ht
    }
    return @{}
}

function Save-State($state) {
    if ($script:StateSchemaTooNew) { Write-Warning "Installationsstand nicht gespeichert (Schema zu neu): $StateFile"; return }
    $state['schema'] = $script:SchemaVersion
    New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
    [void](Save-FileBackup $StateFile)
    # erst daneben schreiben, dann tauschen: ein Abbruch lässt die alte Datei heil
    Write-SharedFile $StateFile ($state | ConvertTo-Json -Depth 5)
}

# Version aus Tag: alles ab der ersten Ziffer (version_3.0.0-beta1 -> 3.0.0-beta1)
function ConvertTo-Version([string]$tag) {
    if ($tag -match '(\d.*)$') { return $Matches[1] }
    return $tag
}

function Get-Latest($app) {
    switch ($app.Type) {
        'github' {
            $uri = "https://api.github.com/repos/$($app.Source)/releases?per_page=30"
            $rels = Invoke-GitHubApi $uri
            $rels = $rels | Where-Object { -not $_.draft }
            if ($app.Channel -ne 'pre') { $rels = $rels | Where-Object { -not $_.prerelease } }
            if ($app.TagFilter) { $rels = $rels | Where-Object { $_.tag_name -match $app.TagFilter } }
            foreach ($r in $rels) {
                $asset = $r.assets | Where-Object { $_.name -match $app.AssetPattern } | Select-Object -First 1
                if ($asset) {
                    $sha = $null
                    if ($asset.PSObject.Properties['digest'] -and $asset.digest -like 'sha256:*') { $sha = $asset.digest.Substring(7) }
                    return [pscustomobject]@{
                        Version = ConvertTo-Version $r.tag_name
                        Tag     = $r.tag_name
                        Url     = $asset.browser_download_url
                        File    = $asset.name
                        Sha256  = $sha
                        Pre     = [bool]$r.prerelease
                    }
                }
            }
            throw "Kein passendes Asset ('$($app.AssetPattern)') in $($app.Source) gefunden."
        }
        'url' {
            $file = [IO.Path]::GetFileName(([uri]$app.Source).AbsolutePath)
            $ver = [IO.Path]::GetFileNameWithoutExtension($file)
            if ($ver -match '(\d[\d\.]*[\w\.-]*)') { $ver = $Matches[1] }
            return [pscustomobject]@{ Version = $ver; Tag = $ver; Url = $app.Source; File = $file; Sha256 = $null; Pre = $false }
        }
        default { throw "Unbekannter Typ '$($app.Type)' bei $($app.Name)." }
    }
}

# Versionen vergleichen nach SemVer-Regeln, tolerant für "26.3", "2021.01", "2026.11-RC1".
# Ergebnis: -1 (a älter), 0 (gleich), 1 (a neuer)
#   - Build-Infos nach "+" zählen nicht (1.0.0+abc = 1.0.0)
#   - Zahlenteile numerisch, fehlende Teile = 0 (26.3 = 26.3.0)
#   - ohne Zusatz ist neuer als mit (3.0.0 > 3.0.0-rc1 > 3.0.0-beta2 > 3.0.0-beta1 > 3.0.0-alpha15)
#   - im Zusatz: Zahlen numerisch (beta10 > beta9), Text alphabetisch, Zahl < Text
function Split-VersionTokens([string]$s) {
    return @([regex]::Matches($s, '\d+|[A-Za-z]+') | ForEach-Object { $_.Value })
}

function Compare-Version([string]$a, [string]$b) {
    $a = ([string]$a).Trim() -replace '\+.*$', ''
    $b = ([string]$b).Trim() -replace '\+.*$', ''
    if ($a -ieq $b) { return 0 }

    $aCore, $aPre = $a -split '-', 2
    $bCore, $bPre = $b -split '-', 2

    $an = @($aCore -split '\.'); $bn = @($bCore -split '\.')
    $len = [Math]::Max($an.Count, $bn.Count)
    for ($i = 0; $i -lt $len; $i++) {
        $x = if ($i -lt $an.Count) { $an[$i] } else { '0' }
        $y = if ($i -lt $bn.Count) { $bn[$i] } else { '0' }
        $xi = 0L; $yi = 0L
        $xNum = [long]::TryParse($x, [ref]$xi); $yNum = [long]::TryParse($y, [ref]$yi)
        if ($xNum -and $yNum) {
            if ($xi -ne $yi) { if ($xi -lt $yi) { return -1 } else { return 1 } }
        } else {
            $c = [string]::Compare($x, $y, $true)
            if ($c -ne 0) { if ($c -lt 0) { return -1 } else { return 1 } }
        }
    }

    if (-not $aPre -and -not $bPre) { return 0 }
    if (-not $aPre) { return 1 }
    if (-not $bPre) { return -1 }

    $at = Split-VersionTokens $aPre; $bt = Split-VersionTokens $bPre
    $len = [Math]::Max($at.Count, $bt.Count)
    for ($i = 0; $i -lt $len; $i++) {
        if ($i -ge $at.Count) { return -1 }   # kürzer = älter (beta < beta.1)
        if ($i -ge $bt.Count) { return 1 }
        $x = $at[$i]; $y = $bt[$i]
        $xi = 0L; $yi = 0L
        $xNum = [long]::TryParse($x, [ref]$xi); $yNum = [long]::TryParse($y, [ref]$yi)
        if ($xNum -and $yNum) {
            if ($xi -ne $yi) { if ($xi -lt $yi) { return -1 } else { return 1 } }
        } elseif ($xNum) { return -1 }
        elseif ($yNum) { return 1 }
        else {
            $c = [string]::Compare($x, $y, $true)
            if ($c -ne 0) { if ($c -lt 0) { return -1 } else { return 1 } }
        }
    }
    return 0
}

# Installierte Version: aus State, sonst aus vorhandenen Ordnern <Name>-<ziffer...>
function Get-Installed($app, $state) {
    $folder = Get-InstalledFolder $app $state
    if (-not $folder) { return $null }
    $s = $state[$app.Name]
    if ($s -and $s.Version -and $s.Folder -eq $folder) { return $s.Version }
    return $folder.Substring($app.Name.Length + 1)
}

# Archive werden nach der Installation gelöscht; was liegen blieb (Abbruch, alte
# Versionen von setup-apps), fliegt nach 30 Tagen raus.
function Clear-OldDownloads([int]$days = 30) {
    if (-not (Test-Path $DownloadDir)) { return }
    Get-ChildItem $DownloadDir -File | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$days) } |
        Remove-Item -Force -ErrorAction SilentlyContinue
}

function Save-Download($latest) {
    if (-not (Test-Path $DownloadDir)) { New-Item -ItemType Directory -Path $DownloadDir | Out-Null }
    $target = Join-Path $DownloadDir $latest.File
    if (Test-Path $target) {
        if ($latest.Sha256 -and (Get-FileHash $target -Algorithm SHA256).Hash -ne $latest.Sha256.ToUpper()) {
            Remove-Item $target -Force
        } else {
            Write-Host "  Download vorhanden: $($latest.File)"
            return $target
        }
    }
    Write-Host "  Lade $($latest.Url)"
    $part = "$target.$([guid]::NewGuid().ToString('N').Substring(0, 8)).part"   # eigener Name je Lauf
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        # kein Gesamtlimit (große Pakete, langsame Leitung), aber Abbruch bei 60 s Stillstand
        & $curl.Source -L --fail --retry 3 --connect-timeout 30 --speed-limit 1024 --speed-time 60 --progress-bar -o $part $latest.Url
        if ($LASTEXITCODE -ne 0) { Remove-Item $part -Force -ErrorAction SilentlyContinue; throw "Download fehlgeschlagen (curl $LASTEXITCODE)." }
    } else {
        Invoke-WebRequest -Uri $latest.Url -OutFile $part -UseBasicParsing -TimeoutSec 1800
    }
    if ($latest.Sha256) {
        $hash = (Get-FileHash $part -Algorithm SHA256).Hash
        if ($hash -ne $latest.Sha256.ToUpper()) { Remove-Item $part -Force; throw "SHA256 stimmt nicht für $($latest.File)." }
        Write-Host '  SHA256 ok'
    }
    # Move ohne Überschreiben: war ein anderer Lauf schneller, bleibt seine gleiche Datei
    # unberührt liegen, er entpackt sie vielleicht gerade.
    try { [IO.File]::Move($part, $target) }
    catch {
        if (-not (Test-Path $target)) { throw }
        if ((Get-FileHash $target -Algorithm SHA256).Hash -eq (Get-FileHash $part -Algorithm SHA256).Hash) { Remove-Item $part -Force }
        else { Move-Item $part $target -Force }
    }
    return $target
}

function Expand-Package([string]$file, [string]$dest) {
    $tmp = "$dest.tmp"
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $ext = [IO.Path]::GetExtension($file).ToLower()
    if ($ext -in '.zip', '.7z', '.gz', '.tgz', '.xz', '.tar') {
        Write-Host "  Entpacke nach $dest"
        & "$env:SystemRoot\System32\tar.exe" -xf $file -C $tmp
        if ($LASTEXITCODE -ne 0) {
            if ($ext -eq '.zip') { Expand-Archive -Path $file -DestinationPath $tmp -Force }
            else { throw "Entpacken fehlgeschlagen (tar $LASTEXITCODE): $file" }
        }
    } else {
        # einzelne Datei (z.B. portable .exe) einfach kopieren
        Copy-Item $file $tmp
    }
    # genau ein Unterordner und keine Dateien -> eine Ebene hochziehen
    $items = @(Get-ChildItem $tmp -Force)
    if ($items.Count -eq 1 -and $items[0].PSIsContainer) {
        Move-Item $items[0].FullName $dest
        Remove-Item $tmp -Force
    } else {
        Move-Item $tmp $dest
    }
}

function Set-Junction([string]$link, [string]$target) {
    if (Test-Path $link) {
        $item = Get-Item $link -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            [IO.Directory]::Delete($link)      # löscht nur den Link, nicht den Inhalt
        } else {
            Write-Warning "  $link ist ein echter Ordner, keine Junction - übersprungen."
            return $false
        }
    }
    New-Item -ItemType Junction -Path $link -Target $target | Out-Null
    return $true
}

# Verknüpfungen nur als Benutzer: erhöht würden sie im falschen Profil landen
function Test-ShortcutAllowed([bool]$elevated, [bool]$noShortcut) {
    return (-not $elevated -and -not $noShortcut)
}

function Set-Shortcut($app, [string]$baseDir) {
    $exe = Find-AppExe $app $baseDir
    if (-not $exe) { Write-Warning "  Keine Programmdatei '$($app.Exe)' gefunden, keine Verknüpfung."; return }
    if (-not (Test-Path $StartMenu)) { New-Item -ItemType Directory -Path $StartMenu | Out-Null }
    $lnk = Join-Path $StartMenu "$($app.Name).lnk"
    $shell = New-Object -ComObject WScript.Shell
    $sc = $shell.CreateShortcut($lnk)
    $sc.TargetPath = $exe
    $sc.WorkingDirectory = Split-Path $exe
    $sc.Description = "$($app.Name) (Portable, Setup-Apps)"
    $sc.Save()
    Write-Host "  Verknüpfung: $lnk"
}

# Startmenü-Eintrag für das Skript selbst: Programme\Portable Apps\Setup-Apps Script
function Set-ScriptShortcut {
    if (-not (Test-ShortcutAllowed $script:Elevated $NoShortcut)) { return }
    $cmd = Join-Path (Get-SelfInstallDir $ScriptDir) 'Setup-Apps.cmd'
    if (-not (Test-Path $cmd)) { return }
    $lnk = Join-Path $StartMenu 'Setup-Apps Script.lnk'
    if ($DryRun) { Write-Host "[DryRun] würde Startmenü-Eintrag anlegen: $lnk"; return }
    if (-not (Test-Path $StartMenu)) { New-Item -ItemType Directory -Path $StartMenu | Out-Null }
    $shell = New-Object -ComObject WScript.Shell
    $sc = $shell.CreateShortcut($lnk)
    $changed = ($sc.TargetPath -ne $cmd)
    $sc.TargetPath = $cmd
    $sc.WorkingDirectory = Split-Path $cmd
    $sc.Description = 'setup-apps: Portable Apps installieren und aktualisieren'
    $icon = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (Test-Path $icon) { $sc.IconLocation = "$icon,0" }
    $sc.Save()
    if ($changed) { Write-Host "Verknüpfung: $lnk" }
}

# Transaktionaler Install: erst in Staging unter dem Cache entpacken, dann
# per Rename in den Versionsordner tauschen. Schlaegt etwas fehl, bleiben
# bisherige Version, Junction und State unangetastet.
function Get-InstallStagingPath([string]$cacheDir, [string]$name, [string]$version, [string]$id) {
    return (Join-Path $cacheDir "staging\install-$name-$version-$id")
}
# Ordner nur vertrauen, wenn der State ihn als installiert kennt; sonst kann
# er ein Rest eines abgebrochenen Laufs sein und wird ersetzt.
function Test-InstallFolderTrusted($stateEntry, [string]$folder) {
    return [bool]($stateEntry -and $stateEntry.Folder -eq $folder)
}
function Move-StagedInstall([string]$staging, [string]$dest) {
    $aside = $null
    if (Test-Path $dest) {
        $aside = "$dest.old-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        Move-Item $dest $aside
    }
    try {
        Move-Item $staging $dest
    } catch {
        if ($aside -and (Test-Path $aside) -and -not (Test-Path $dest)) { Move-Item $aside $dest }
        throw
    }
    if ($aside -and (Test-Path $aside)) { Remove-Item $aside -Recurse -Force -ErrorAction SilentlyContinue }
}

function Install-App($app, $latest, $state) {
    $folder = "$($app.Name)-$($latest.Version)"
    $dest = Join-Path $AppDir $folder
    Write-Host ""
    Show-SafeColorText "== $($app.Name) $($latest.Version)" -Color Nav
    if ($DryRun) { Write-Host "  [DryRun] würde $($latest.File) nach $dest installieren"; return }

    if ((Test-Path $dest) -and (Test-InstallFolderTrusted $state[$app.Name] $folder)) {
        Write-Host "  Ordner existiert schon: $dest"
    } else {
        $file = Save-Download $latest
        $staging = Get-InstallStagingPath $CacheDir $app.Name $latest.Version ([guid]::NewGuid().ToString('N').Substring(0, 8))
        try {
            New-Item -ItemType Directory -Path (Split-Path $staging -Parent) -Force | Out-Null
            Expand-Package $file $staging
            Move-StagedInstall $staging $dest
            Remove-Item $file -Force -ErrorAction SilentlyContinue
        } catch {
            if (Test-Path $staging) { Remove-Item $staging -Recurse -Force -ErrorAction SilentlyContinue }
            if (Test-Path "$staging.tmp") { Remove-Item "$staging.tmp" -Recurse -Force -ErrorAction SilentlyContinue }
            throw
        }
    }

    $link = Join-Path $AppDir $app.Name
    $base = $dest
    if (Set-Junction $link $dest) { $base = $link; Write-Host "  Junction: $link -> $folder" }
    if (Test-ShortcutAllowed $script:Elevated $NoShortcut) { Set-Shortcut $app $base }
    elseif ($script:Elevated -and -not $NoShortcut) {
        Show-SafeColorText '  Verknüpfung übersprungen (erhöht, falsches Profil).' -Color Muted
    }

    $prev = $state[$app.Name]
    $history = @()
    if ($prev -and $prev.History) { $history = @($prev.History) }
    if ($history -notcontains $folder) { $history += $folder }
    $state[$app.Name] = [pscustomobject]@{
        Version   = $latest.Version
        Folder    = $folder
        Tag       = $latest.Tag
        Installed = (Get-Date).ToString('s')
        History   = $history
    }
    Save-State $state
    Show-SafeColorText "  fertig" -Color Ok
}

function Invoke-PruneCore($apps, $state) {
    foreach ($app in $apps) {
        $s = $state[$app.Name]
        if (-not $s -or -not $s.History) { continue }
        $hist = @($s.History)
        $old = @($hist | Where-Object { $_ -ne $s.Folder })
        $toRemove = @()
        if ($old.Count -gt ($Keep - 1)) { $toRemove = $old[0..($old.Count - $Keep)] }
        foreach ($f in $toRemove) {
            $p = Join-Path $AppDir $f
            if ($DryRun) { Write-Host "[DryRun] würde löschen: $p"; continue }
            if (Test-Path $p) { Write-Host "Lösche alte Version: $p"; Remove-Item $p -Recurse -Force }
            $hist = @($hist | Where-Object { $_ -ne $f })
        }
        if (-not $DryRun) { $s.History = $hist }
    }
    if (-not $DryRun) { Save-State $state }
}

function Invoke-Prune($apps, $state) {
    return (Invoke-WithRunLock 'Prune' { Invoke-PruneCore $apps $state; return $true })
}

# Start-Housekeeping (1.10.0): eigene Reste abgebrochener Laeufe, aelter als
# 24h, werden weggeraeumt. Nur eigene Muster an eigenen Orten, nichts Fremdes:
# staging\install-* und Downloads-.part im Cache, *.old-<id> im App-Ordner,
# *.tmp-<guid> von Write-SharedFile in Cache/Settings. DryRun meldet nur.
function Test-HousekeepingCandidate([string]$name, [datetime]$lastWrite, [datetime]$now) {
    if (($now - $lastWrite).TotalHours -le 24) { return $false }
    return ($name -match '^install-' -or $name -match '\.old-[0-9a-f]{8}$' -or
            $name -match '\.tmp-[0-9a-f]{32}$' -or $name -match '\.part$')
}
function Get-HousekeepingItems([string]$cacheRoot, [string]$appsRoot, [string]$cfgRoot, [datetime]$now) {
    $found = @()
    $spots = @(
        @{ Dir = (Join-Path $cacheRoot 'staging'); Pattern = '^install-' }
        @{ Dir = (Join-Path $cacheRoot 'downloads'); Pattern = '\.part$|\.tmp-[0-9a-f]{32}$' }
        @{ Dir = $cacheRoot; Pattern = '\.tmp-[0-9a-f]{32}$' }
        @{ Dir = $cfgRoot; Pattern = '\.tmp-[0-9a-f]{32}$' }
        @{ Dir = $appsRoot; Pattern = '\.old-[0-9a-f]{8}$' }
    )
    foreach ($spot in $spots) {
        if (-not $spot.Dir -or -not (Test-Path $spot.Dir)) { continue }
        foreach ($item in (Get-ChildItem $spot.Dir -Force -ErrorAction SilentlyContinue)) {
            if ($item.Name -match $spot.Pattern -and (Test-HousekeepingCandidate $item.Name $item.LastWriteTime $now)) {
                $found += $item.FullName
            }
        }
    }
    return @($found | Select-Object -Unique)
}
function Invoke-Housekeeping {
    $items = @(Get-HousekeepingItems $CacheDir $AppDir $ConfigDir (Get-Date))
    if ($items.Count -eq 0) { return }
    foreach ($itemPath in $items) {
        if ($DryRun) { Show-SafeColorText "[DryRun] Housekeeping wuerde alten Rest loeschen: $itemPath" -Color Muted }
        else {
            Remove-Item $itemPath -Recurse -Force -ErrorAction SilentlyContinue
            if (-not (Test-Path $itemPath)) { Show-SafeColorText "Housekeeping: alten Rest geloescht: $itemPath" -Color Muted }
        }
    }
}

# --- Optimierung: Programme da? Junction/Verknüpfung auf aktuelle Version? --
function Test-SamePath([string]$a, [string]$b) {
    if (-not $a -or -not $b) { return $false }
    return ($a.TrimEnd('\') -ieq $b.TrimEnd('\'))
}

function Find-AppExe($app, [string]$baseDir) {
    if (-not $app.Exe -or -not (Test-Path $baseDir)) { return $null }
    $direct = Join-Path $baseDir $app.Exe
    if (Test-Path $direct) { return $direct }
    $found = Get-ChildItem $baseDir -Recurse -Filter (Split-Path $app.Exe -Leaf) -File -ErrorAction SilentlyContinue |
        Sort-Object { $_.FullName.Length } | Select-Object -First 1
    if ($found) { return $found.FullName }
    return $null
}

function Get-InstalledFolder($app, $state) {
    $pattern = '^' + [regex]::Escape($app.Name) + '[-_](\d.*)$'
    $s = $state[$app.Name]
    if ($s -and $s.Folder -and (Test-Path (Join-Path $AppDir $s.Folder))) {
        # Zeigt die Junction auf eine neuere Version als der State, war ein anderes Konto
        # dran oder der Lauf brach vor dem State ab. Dann gilt die Junction.
        $link = Get-Item (Join-Path $AppDir $app.Name) -Force -ErrorAction SilentlyContinue
        $target = if ($link) { [string]@($link.Target)[0] } else { '' }
        if ($target -and (Test-Path $target)) {
            $leaf = Split-Path $target -Leaf
            if ($leaf -match $pattern -and (Compare-Version $Matches[1] $s.Version) -gt 0) { return $leaf }
        }
        return $s.Folder
    }
    # bei mehreren Ordnern die höchste Version nehmen
    $best = $null; $bestFolder = $null
    foreach ($d in (Get-ChildItem $AppDir -Directory -ErrorAction SilentlyContinue)) {
        if ($d.Name -match '\.tmp$|\.old-[0-9a-f]{8}$' -or $d.Name -notmatch $pattern) { continue }
        $v = $Matches[1]
        if (-not $best -or (Compare-Version $v $best) -gt 0) { $best = $v; $bestFolder = $d.Name }
    }
    return $bestFolder
}

function Get-ShortcutTarget([string]$lnk) {
    if (-not (Test-Path $lnk)) { return $null }
    try {
        $shell = New-Object -ComObject WScript.Shell
        return $shell.CreateShortcut($lnk).TargetPath
    } catch { return $null }
}

# Funde als Liste; Type Missing ist nicht reparierbar, Rest schon.
function Get-OptimizationIssues($apps, $state) {
    $issues = @()
    foreach ($app in $apps) {
        if (Test-SelfApp $app) { continue }
        $folder = Get-InstalledFolder $app $state
        $entry = $state[$app.Name]
        if ($entry -and $entry.Folder -and -not (Test-Path (Join-Path $AppDir $entry.Folder))) {
            if ($folder) {
                $issues += [pscustomobject]@{ Type = 'State'; App = $app; Folder = $folder; Text = "$($app.Name): Installationsstand zeigt auf geloeschten Ordner $($entry.Folder), vorhanden ist $folder" }
            } else {
                $issues += [pscustomobject]@{ Type = 'StateMissing'; App = $app; Text = "$($app.Name): Installationsstand zeigt auf geloeschten Ordner $($entry.Folder), keine Version vorhanden (Installation nötig)" }
                continue
            }
        }
        if (-not $folder) { continue }
        if ($entry -and $entry.Folder -eq $folder -and $entry.Version) {
            $pattern = '^' + [regex]::Escape($app.Name) + '[-_](\d.*)$'
            if ($folder -match $pattern -and $Matches[1] -ne [string]$entry.Version) {
                $issues += [pscustomobject]@{ Type = 'StateVersion'; App = $app; Folder = $folder; Version = $Matches[1]; Text = "$($app.Name): Installationsstand sagt Version $($entry.Version), Ordner $folder ist $($Matches[1])" }
            }
        }
        $dest = Join-Path $AppDir $folder
        $exe = Find-AppExe $app $dest
        if (-not $exe) {
            $issues += [pscustomobject]@{ Type = 'Missing'; App = $app; Text = "$($app.Name): Programmdatei '$($app.Exe)' fehlt in $folder (Installation nötig)" }
            continue
        }
        $link = Join-Path $AppDir $app.Name
        $linkOk = $false
        if (Test-Path $link) {
            $item = Get-Item $link -Force
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -and $item.Target) {
                $linkOk = Test-SamePath ([string]@($item.Target)[0]) $dest
            }
        }
        if (-not $linkOk) {
            $linkItem = Get-Item $link -Force -ErrorAction SilentlyContinue
            $linkTarget = if ($linkItem -and $linkItem.Target) { [string]@($linkItem.Target)[0] } else { '' }
            $jText = if ($linkTarget -and -not (Test-Path $linkTarget)) { "$($app.Name): Junction zeigt ins Leere ($linkTarget), aktuell ist $folder" }
                     else { "$($app.Name): Junction zeigt nicht auf $folder" }
            $issues += [pscustomobject]@{ Type = 'Junction'; App = $app; Folder = $folder; Text = $jText }
        }
        if (Test-ShortcutAllowed $script:Elevated $NoShortcut) {
            $rel = $exe.Substring($dest.Length).TrimStart('\')
            $expected = Join-Path $link $rel
            $lnk = Join-Path $StartMenu "$($app.Name).lnk"
            $target = Get-ShortcutTarget $lnk
            if (-not (Test-SamePath $target $expected)) {
                $shown = if ($target) { $target } else { 'fehlt' }
                $issues += [pscustomobject]@{ Type = 'Shortcut'; App = $app; Folder = $folder; Text = "$($app.Name): Verknüpfung zeigt auf $shown statt $expected" }
            }
        }
    }
    if (Test-ShortcutAllowed $script:Elevated $NoShortcut) {
        $flatCmd = Join-Path (Get-SelfInstallDir $ScriptDir) 'Setup-Apps.cmd'
        if (Test-Path $flatCmd) {
            $target = Get-ShortcutTarget (Join-Path $StartMenu 'Setup-Apps Script.lnk')
            if (-not (Test-SamePath $target $flatCmd)) {
                $issues += [pscustomobject]@{ Type = 'ScriptShortcut'; App = $null; Text = "Setup-Apps Script: Verknüpfung zeigt nicht auf $flatCmd" }
            }
        }
    }
    return $issues
}

function Invoke-Optimization($apps, $state, [bool]$ask) {
    $issues = @(Get-OptimizationIssues $apps $state)
    if ($issues.Count -eq 0) { return $false }
    Write-Host ''
    foreach ($i in $issues) { Show-SafeColorText "  ! $($i.Text)" -Color Action }
    $fixable = @($issues | Where-Object { $_.Type -notin 'Missing', 'StateMissing' })
    if ($fixable.Count -eq 0) { return $true }
    if ($DryRun) {
        Show-SafeColorText '[DryRun] Optimierung würde Junctions/Verknüpfungen auf die aktuelle Version setzen.' -Color Muted
        return $true
    }
    if ($ask) {
        if (-not (Read-YesNo 'Optimierungspotenzial erkannt - laufen lassen?')) { return $true }
    } else {
        Show-SafeColorText 'Optimierungspotenzial erkannt - repariere Junctions/Verknüpfungen ...' -Color Action
    }
    $stateChanged = $false
    foreach ($i in $fixable) {
        switch ($i.Type) {
            'Junction' { [void](Set-Junction (Join-Path $AppDir $i.App.Name) (Join-Path $AppDir $i.Folder)) }
            'Shortcut' { Set-Shortcut $i.App (Join-Path $AppDir $i.App.Name) }
            'ScriptShortcut' { Set-ScriptShortcut }
            'State' {
                $state[$i.App.Name].Folder = $i.Folder
                $vPattern = '^' + [regex]::Escape($i.App.Name) + '[-_](\d.*)$'
                if ($i.Folder -match $vPattern) { $state[$i.App.Name].Version = $Matches[1] }
                $stateChanged = $true
            }
            'StateVersion' { $state[$i.App.Name].Version = $i.Version; $stateChanged = $true }
        }
    }
    if ($stateChanged) { Save-State $state }
    Show-SafeColorText 'Optimierung fertig.' -Color Ok
    return $true
}

# --- Status ------------------------------------------------------------------

# --- Git-Ordner: lokale Arbeitskopien automatisch aktualisieren -------------
# Reine Funktionen (Tests): Pfade $env:-Form, Repo-Normalisierung, Status.
function Resolve-EnvPath([string]$path, $envMap) {
    if (-not $path) { return $null }
    $get = {
        param($n)
        if ($envMap -and $envMap.ContainsKey($n)) { return $envMap[$n] }
        return [Environment]::GetEnvironmentVariable($n)
    }
    $missing = $null
    $out = [regex]::Replace($path, '\$env:([A-Za-z_][A-Za-z0-9_]*)|%([A-Za-z_][A-Za-z0-9_]*)%', {
        param($m)
        $n = if ($m.Groups[1].Value) { $m.Groups[1].Value } else { $m.Groups[2].Value }
        $v = & $get $n
        if (-not $v) { $script:EnvPathMissing = $n; return $m.Value }
        return $v
    })
    if ($script:EnvPathMissing) { $missing = $script:EnvPathMissing; $script:EnvPathMissing = $null; throw "Umgebungsvariable $missing ist nicht gesetzt (Pfad: $path)" }
    return $out
}
function ConvertTo-EnvPath([string]$path, $roots) {
    if (-not $path) { return $path }
    if ($path -match '^\$env:' -or $path -match '^%[A-Za-z_]+%') { return $path }
    if (-not $roots) {
        $roots = @{}
        foreach ($n in 'APPDATA', 'LOCALAPPDATA', 'USERPROFILE', 'OneDrive') {
            $v = [Environment]::GetEnvironmentVariable($n)
            if ($v) { $roots[$n] = $v }
        }
    }
    # längste Wurzel gewinnt (APPDATA vor USERPROFILE)
    foreach ($n in @($roots.Keys | Sort-Object { $roots[$_].Length } -Descending)) {
        $root = $roots[$n].TrimEnd('\')
        if ($path -ieq $root) { return "`$env:$n" }
        if ($path.StartsWith("$root\", [StringComparison]::OrdinalIgnoreCase)) {
            return "`$env:$n" + $path.Substring($root.Length)
        }
    }
    return $path
}
function Resolve-GitRepoUrl([string]$value) {
    if (-not $value) { return $null }
    $value = $value.Trim()
    if ($value -match '^[\w.-]+/[\w.-]+$') { return "https://github.com/$value.git" }
    if ($value -match '^https://github\.com/([\w.-]+)/([\w.-]+?)(\.git)?/?$') { return "https://github.com/$($Matches[1])/$($Matches[2]).git" }
    return $value
}
function Get-GitFolderName([string]$repo) {
    $n = ($repo.TrimEnd('/') -split '/')[-1]
    return ($n -replace '\.git$', '')
}
# Status-Entscheidung ohne git-Aufruf: aktuell/Update/fehlt/FEHLER
function Get-GitFolderStatus([bool]$exists, [bool]$isRepo, [bool]$dirty, [string]$localSha, [string]$remoteSha, [bool]$diverged) {
    if (-not $exists) { return 'fehlt' }
    if (-not $isRepo) { return 'FEHLER' }
    if ($dirty -or $diverged) { return 'FEHLER' }
    if (-not $remoteSha) { return 'FEHLER' }
    if ($localSha -eq $remoteSha) { return 'aktuell' }
    return 'Update'
}
function Invoke-Git([string[]]$gitArgs) {
    # git schreibt auch erwartete Fehler auf stderr (z.B. cat-file auf ein
    # lokal unbekanntes Objekt). Unter EAP Stop wuerde PS 5.1 daraus einen
    # Abbruch machen statt den Exitcode zu liefern, darum hier Continue.
    $ErrorActionPreference = 'Continue'
    $out = & git @gitArgs 2>&1
    return [pscustomobject]@{ Code = $LASTEXITCODE; Text = (@($out) -join "`n").Trim() }
}
function Get-GitFolderRows([int]$startNr) {
    $rows = @(); $i = $startNr
    $hasGit = [bool](Get-Command git -ErrorAction SilentlyContinue)
    foreach ($g in $script:GitFolders) {
        $i++
        $branch = if ($g.Branch) { $g.Branch } else { 'main' }
        $name = if ($g.Name) { $g.Name } else { Get-GitFolderName $g.Repo }
        $inst = $null; $neu = $null; $status = 'FEHLER'
        try {
            if (-not $hasGit) { throw 'git ist nicht installiert oder nicht im PATH' }
            $path = Resolve-EnvPath $g.Path
            $url = Resolve-GitRepoUrl $g.Repo
            $exists = Test-Path $path
            $isRepo = $exists -and (Test-Path (Join-Path $path '.git'))
            $dirty = $false; $localSha = $null; $diverged = $false
            if ($isRepo) {
                $localSha = (Invoke-Git @('-C', $path, 'rev-parse', 'HEAD')).Text
                $cur = (Invoke-Git @('-C', $path, 'rev-parse', '--abbrev-ref', 'HEAD')).Text
                $inst = "$($localSha.Substring(0, [Math]::Min(7, $localSha.Length))) ($cur)"
                $dirty = [bool](Invoke-Git @('-C', $path, 'status', '--porcelain')).Text
            }
            $remoteSha = $null
            $ls = Invoke-Git @('ls-remote', $url, "refs/heads/$branch")
            if ($ls.Code -eq 0 -and $ls.Text) { $remoteSha = ($ls.Text -split '\s+')[0] }
            if ($isRepo -and $remoteSha -and $localSha -ne $remoteSha) {
                # divergiert? Remote-Commit lokal unbekannt oder kein Vorfahre
                $known = (Invoke-Git @('-C', $path, 'cat-file', '-e', "$remoteSha^{commit}")).Code -eq 0
                if ($known) {
                    $diverged = (Invoke-Git @('-C', $path, 'merge-base', '--is-ancestor', $localSha, $remoteSha)).Code -ne 0
                }
            }
            $status = Get-GitFolderStatus $exists $isRepo $dirty $localSha $remoteSha $diverged
            $neu = if ($dirty) { 'lokale Änderungen' }
                   elseif ($diverged) { 'divergiert' }
                   elseif ($exists -and -not $isRepo) { 'kein Git-Repo' }
                   elseif ($remoteSha) { "$($remoteSha.Substring(0, 7)) ($branch)" }
                   else { "Branch $branch nicht gefunden" }
        } catch { $neu = $_.Exception.Message; $status = 'FEHLER' }
        $rows += [pscustomobject]@{
            Nr = $i; Name = $name; Installiert = $inst; Neueste = $neu; Status = $status
            Quelle = 'git'; App = [pscustomobject]@{ Name = $name; Type = 'git'; GitFolder = $g }; Latest = $null
        }
    }
    return $rows
}
function Update-GitFolder($g) {
    $branch = if ($g.Branch) { $g.Branch } else { 'main' }
    $name = if ($g.Name) { $g.Name } else { Get-GitFolderName $g.Repo }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Show-SafeColorText "  $name übersprungen: git ist nicht installiert oder nicht im PATH" -Color Error; return
    }
    $path = Resolve-EnvPath $g.Path
    $url = Resolve-GitRepoUrl $g.Repo
    if (-not (Test-Path $path)) {
        if ($DryRun) { Write-Host "  [DryRun] würde $name klonen: $url -> $path"; return }
        $parent = Split-Path -Parent $path
        if ($parent -and -not (Test-Path $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        Write-Host "  Klone $name ($branch) nach $path ..."
        $r = Invoke-Git @('clone', '--branch', $branch, $url, $path)
        if ($r.Code -ne 0) { throw "git clone fehlgeschlagen: $($r.Text)" }
        Show-SafeColorText "  $name geklont." -Color Ok; return
    }
    if (-not (Test-Path (Join-Path $path '.git'))) {
        Show-SafeColorText "  $name übersprungen: $path existiert, ist aber kein Git-Repo. Nichts überschrieben." -Color Error; return
    }
    if ((Invoke-Git @('-C', $path, 'status', '--porcelain')).Text) {
        Show-SafeColorText "  $name übersprungen: lokale Änderungen in $path. Erst committen/stashen, setup-apps überschreibt nichts." -Color Action; return
    }
    if ($DryRun) { Write-Host "  [DryRun] würde $name aktualisieren (fetch + pull --ff-only) in $path"; return }
    $f = Invoke-Git @('-C', $path, 'fetch', 'origin', $branch)
    if ($f.Code -ne 0) { throw "git fetch fehlgeschlagen: $($f.Text)" }
    $p = Invoke-Git @('-C', $path, 'pull', '--ff-only', 'origin', $branch)
    if ($p.Code -ne 0) {
        Show-SafeColorText "  $name übersprungen: kein Fast-Forward möglich (divergiert?). Nichts verändert." -Color Action; return
    }
    Show-SafeColorText "  $name aktuell." -Color Ok
}
# Vorhandenes Git-Repo uebernehmen: Remote-URL auf owner/repo normalisieren
# (GitHub https/ssh), andere URLs unveraendert lassen.
function ConvertTo-GitFolderRepo([string]$remoteUrl) {
    if (-not $remoteUrl) { return $null }
    $u = $remoteUrl.Trim()
    if ($u -match '^(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)([\w.-]+/[\w.-]+?)(?:\.git)?/?$') { return $Matches[1] }
    return $u
}
# Aus git-Ausgabe (Remote-URL + Branch) den Eintrag bauen, rein/testbar.
# Kein Remote oder detached HEAD: Problem melden, nichts raten.
function Get-GitFolderEntryFromProbe([string]$remoteUrl, [string]$branch, [string]$path, [string]$name) {
    if (-not $remoteUrl) { return [pscustomobject]@{ Entry = $null; Problem = 'kein Remote (origin) im Ordner gefunden' } }
    if (-not $branch -or $branch -eq 'HEAD') { return [pscustomobject]@{ Entry = $null; Problem = 'detached HEAD, kein Branch ausgecheckt' } }
    $repo = ConvertTo-GitFolderRepo $remoteUrl
    if (-not $name) { $name = Get-GitFolderName $repo }
    return [pscustomobject]@{
        Entry = [pscustomobject]@{ Name = $name; Repo = $repo; Path = (ConvertTo-EnvPath $path); Branch = $branch }
        Problem = $null
    }
}
# Repo/Branch aus vorhandenem Ordner auslesen, aendert nichts im Ordner.
function Get-ExistingGitFolderInfo([string]$path, [string]$name) {
    $resolved = Resolve-EnvPath $path
    if (-not (Test-Path (Join-Path $resolved '.git'))) {
        return [pscustomobject]@{ Entry = $null; Problem = "$path ist kein vorhandenes Git-Repo" }
    }
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        return [pscustomobject]@{ Entry = $null; Problem = 'git ist nicht installiert oder nicht im PATH' }
    }
    $remote = Invoke-Git @('-C', $resolved, 'remote', 'get-url', 'origin')
    $branch = Invoke-Git @('-C', $resolved, 'symbolic-ref', '--short', 'HEAD')
    return Get-GitFolderEntryFromProbe $(if ($remote.Code -eq 0) { $remote.Text } else { $null }) $branch.Text $path $name
}
# Kandidaten fuer die Uebernahme: vorhandene Git-Ordner, die noch nicht
# eingetragen sind. Rein/testbar, Eingabe sind Pfade.
function Select-GitFolderCandidates($paths, $registeredPaths) {
    $known = @($registeredPaths | ForEach-Object { (Resolve-EnvPath $_).TrimEnd('\').ToLowerInvariant() })
    $seen = @{}; $out = @()
    foreach ($path in @($paths)) {
        if (-not $path) { continue }
        $key = (Resolve-EnvPath $path).TrimEnd('\').ToLowerInvariant()
        if ($seen.ContainsKey($key) -or $known -contains $key) { continue }
        $seen[$key] = $true; $out += $path
    }
    return $out
}
function Find-GitFolderCandidates {
    $found = @()
    $roots = @()
    if ($AppDir -and (Test-Path $AppDir)) { $roots += Get-ChildItem $AppDir -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin 'setup-apps-Cache', 'setup-apps-Config' } }
    if ($env:APPDATA -and (Test-Path $env:APPDATA)) {
        $roots += Get-ChildItem $env:APPDATA -Directory -ErrorAction SilentlyContinue
        $roots += Get-ChildItem $env:APPDATA -Directory -ErrorAction SilentlyContinue | ForEach-Object { Get-ChildItem $_.FullName -Directory -ErrorAction SilentlyContinue }
    }
    foreach ($d in $roots) {
        if (Test-Path (Join-Path $d.FullName '.git')) { $found += $d.FullName }
    }
    return @(Select-GitFolderCandidates $found @($script:GitFolders | ForEach-Object { $_.Path }))
}
function Add-GitFolder([string]$repo, [string]$path, [string]$name, [string]$branch) {
    # Vorhandenes Repo ohne Repo/Branch-Angabe: aus dem Ordner auslesen
    $resolved = Resolve-EnvPath $path
    if ((-not $repo -or -not $branch) -and (Test-Path (Join-Path $resolved '.git'))) {
        $info = Get-ExistingGitFolderInfo $path $name
        if (-not $repo) {
            if (-not $info.Entry) { throw "Git-Ordner nicht uebernommen: $($info.Problem). Repo/Branch bitte manuell angeben (-AddGit <repo> -GitPath <pfad> -GitBranch <branch>)." }
            $repo = $info.Entry.Repo
            if (-not $name) { $name = $info.Entry.Name }
        }
        if (-not $branch -and $info.Entry) { $branch = $info.Entry.Branch }
    }
    if (-not $repo) { throw 'Git-Ordner braucht ein Repo (-AddGit <repo>) oder einen vorhandenen Git-Ordner als -GitPath.' }
    if (-not $branch) { $branch = 'main' }
    if (-not $name) { $name = Get-GitFolderName $repo }
    $stored = ConvertTo-EnvPath $path
    foreach ($g in $script:GitFolders) {
        if ($g.Name -eq $name) { throw "Git-Ordner '$name' gibt es schon (Pfad $($g.Path))" }
        if ((Resolve-EnvPath $g.Path) -ieq (Resolve-EnvPath $stored)) { throw "Pfad $stored ist schon als '$($g.Name)' eingetragen" }
    }
    $entry = [pscustomobject]@{ Name = $name; Repo = $repo; Path = $stored; Branch = $branch }
    $script:GitFolders = @($script:GitFolders) + $entry
    $cfgUrl = if ($config -and $config.PSObject.Properties['ListUrl']) { $config.ListUrl } else { $ListUrl }
    Save-Config $AppDir $cfgUrl $script:CustomLists $script:GitFolders
    Show-SafeColorText "Git-Ordner aufgenommen: $name ($repo, $branch) -> $stored" -Color Ok
    return $entry
}
function Show-GitFolders {
    while ($true) {
        Clear-Screen
        Show-SafeColorText 'Git-Ordner (lokale Arbeitskopien, werden mit aktualisiert)' -Color Nav
        Write-Host ''
        if ($script:GitFolders.Count -eq 0) { Show-SafeColorText '  (noch keine)' -Color Muted }
        for ($i = 0; $i -lt $script:GitFolders.Count; $i++) {
            $g = $script:GitFolders[$i]
            Write-Host "  [$($i + 1)] $($g.Name)  $($g.Repo) ($($g.Branch)) -> $($g.Path)"
        }
        Write-Host ''
        Write-Host '  [a] hinzufügen / Ordner übernehmen   [u] vorhandene Git-Ordner vorschlagen   -Nummer = entfernen   Enter = zurück'
        $in = (Read-Host 'Eingabe').Trim()
        if (-not $in) { return }
        if ($in -match '^-(\d+)$') {
            $n = [int]$Matches[1]
            if ($n -ge 1 -and $n -le $script:GitFolders.Count) {
                $gone = $script:GitFolders[$n - 1]
                if (Read-YesNo "  $($gone.Name) aus der Config entfernen? (Ordner bleibt)") {
                    $script:GitFolders = @($script:GitFolders | Where-Object { $_ -ne $gone })
                    $cfgUrl = if ($config -and $config.PSObject.Properties['ListUrl']) { $config.ListUrl } else { $ListUrl }
                    Save-Config $AppDir $cfgUrl $script:CustomLists $script:GitFolders
                    Show-SafeColorText "Entfernt: $($gone.Name)" -Color Action
                }
            }
            Wait-Enter
        } elseif ($in -ieq 'a') {
            $path = (Read-Host '  Pfad (z. B. $env:APPDATA\PrusaSlicer3-dev\lua)').Trim()
            if ($path) {
                $info = Get-ExistingGitFolderInfo $path ''
                if ($info.Entry) {
                    Write-Host "  Erkannt: $($info.Entry.Repo) ($($info.Entry.Branch)) -> $($info.Entry.Path)"
                    if (Read-YesNo '  So in die Auto-Update-Verwaltung übernehmen?') {
                        try { [void](Add-GitFolder '' $path '' '') }
                        catch { Show-SafeColorText "  $($_.Exception.Message)" -Color Error }
                    }
                } else {
                    Show-SafeColorText "  $($info.Problem) - Repo/Branch manuell:" -Color Action
                    $repo = (Read-Host '  Repo (owner/repo oder URL)').Trim()
                    if ($repo) {
                        $defName = Get-GitFolderName $repo
                        $name = (Read-Host "  Name [Enter = $defName]").Trim()
                        if (-not $name) { $name = $defName }
                        $branch = (Read-Host '  Branch [Enter = main]').Trim()
                        try { [void](Add-GitFolder $repo $path $name $branch) }
                        catch { Show-SafeColorText "  $($_.Exception.Message)" -Color Error }
                    }
                }
            }
            Wait-Enter
        } elseif ($in -ieq 'u') {
            $cands = @(Find-GitFolderCandidates)
            if ($cands.Count -eq 0) { Show-SafeColorText '  Keine weiteren Git-Ordner gefunden.' -Color Muted }
            for ($i = 0; $i -lt $cands.Count; $i++) {
                $info = Get-ExistingGitFolderInfo $cands[$i] ''
                $label = if ($info.Entry) { "$($info.Entry.Repo) ($($info.Entry.Branch))" } else { $info.Problem }
                Write-Host "  [$($i + 1)] $label -> $(ConvertTo-EnvPath $cands[$i])"
            }
            if ($cands.Count -gt 0) {
                $pick = (Read-Host '  Nummer übernehmen, Enter = zurück').Trim()
                if ($pick -match '^\d+$' -and [int]$pick -ge 1 -and [int]$pick -le $cands.Count) {
                    try { [void](Add-GitFolder '' $cands[[int]$pick - 1] '' '') }
                    catch { Show-SafeColorText "  $($_.Exception.Message)" -Color Error }
                }
            }
            Wait-Enter
        }
    }
}

# Startzeile vor den langsamen Checks, Singular/Plural sauber
function Format-StatusCheckLine([int]$appCount, [int]$repoCount) {
    $appWord = if ($appCount -eq 1) { 'App' } else { 'Apps' }
    $repoWord = if ($repoCount -eq 1) { 'GitHub-Repo' } else { 'GitHub-Repos' }
    return "Prüfe $appCount $appWord und $repoCount $repoWord ..."
}

function Get-StatusRows($apps, $state) {
    Show-SafeColorText (Format-StatusCheckLine @($apps).Count @($script:GitFolders).Count) -Color Muted
    $i = 0
    foreach ($app in $apps) {
        $i++
        $latest = $null; $err = $null
        try { $latest = Get-Latest $app } catch { $err = $_.Exception.Message }
        $inst = if (Test-SelfApp $app) { $script:Version } else { Get-Installed $app $state }
        $status = if ($err) { 'FEHLER' }
                  elseif (-not $inst) { 'fehlt' }
                  else {
                      switch (Compare-Version $inst $latest.Version) { -1 { 'Update' } 0 { 'aktuell' } 1 { 'neuer' } }
                  }
        [pscustomobject]@{
            Nr          = $i
            Name        = $app.Name
            Installiert = $inst
            Neueste     = if ($latest) { $latest.Version + $(if ($latest.Pre) { ' (pre)' } else { '' }) } else { $err }
            Status      = $status
            Quelle      = if ($app.PSObject.Properties['SourceList']) { $app.SourceList } else { '' }
            App         = $app
            Latest      = $latest
        }
    }
    if ($script:GitFolders -and $script:GitFolders.Count -gt 0) {
        Get-GitFolderRows $i
    }
}

function Write-StatusTable($rows, $marked) {
    $color = @{ aktuell = 'Ok'; Update = 'Action'; fehlt = 'Action'; neuer = 'Nav'; FEHLER = 'Error' }
    Show-SafeColorText ('  {0,-3} {1,-3} {2,-14} {3,-28} {4,-20} {5,-9} {6}' -f '', 'Nr', 'Name', 'Installiert', 'Neueste', 'Liste', 'Status') -Color Nav
    foreach ($r in $rows) {
        $box = if ($null -ne $marked) { if ($marked -contains $r.Nr) { '[x]' } else { '[ ]' } } else { '' }
        $boxColor = if ($box -eq '[x]') { 'Ok' } else { 'Muted' }
        $inst = if ($r.Installiert) { $r.Installiert } else { '-' }
        if ($inst.Length -gt 27) { $inst = $inst.Substring(0, 24) + '...' }
        $neu = [string]$r.Neueste
        if ($neu.Length -gt 19) { $neu = $neu.Substring(0, 16) + '...' }
        Show-SafeColorText -Segments @(
            @{ Text = ('  {0,-3} ' -f $box); Color = $boxColor }
            @{ Text = ('{0,-3} {1,-14} {2,-28} {3,-20} ' -f $r.Nr, $r.Name, $inst, $neu); Color = 'Text' }
            @{ Text = ('{0,-9} ' -f $r.Quelle); Color = 'Muted' }
            @{ Text = $r.Status; Color = $color[$r.Status] }
        )
    }
}

# Was -Update anfasst. Nicht prüfbare Apps (FEHLER) gehen mit, damit der Lauf sie meldet.
function Select-UpdateRows($rows, [bool]$installedOnly) {
    $sel = @($rows | Where-Object { $_.Status -in 'fehlt', 'Update', 'FEHLER' })
    if ($installedOnly) { $sel = @($sel | Where-Object { $_.Installiert }) }
    return $sel
}

function Invoke-Install($rows, $state) {
    return (Invoke-WithRunLock 'Install/Update' { Invoke-InstallCore $rows $state })
}
function Invoke-InstallCore($rows, $state) {
    if (-not $DryRun) { Clear-OldDownloads }
    # nicht prüfbar ist nicht "nichts zu tun": zählt als Fehler
    $failed = @()
    foreach ($r in @($rows | Where-Object { $_.Status -eq 'FEHLER' })) {
        if ($r.App.Type -eq 'git') {
            Show-SafeColorText "  Git-Ordner $($r.Name) übersprungen: $($r.Neueste)" -Color Action
        } else {
            Show-SafeColorText "  Nicht geprüft: $($r.Name) ($($r.Neueste))" -Color Error
            $failed += $r.Name
        }
    }
    $todo = @($rows | Where-Object { $_.Status -ne 'FEHLER' })
    if ($todo.Count -eq 0 -and -not $failed) { Write-Host 'Nichts zu tun.'; return $true }
    foreach ($r in $todo) {
        try {
            if (Test-SelfApp $r.App) {
                if ($DryRun) { Write-Host "  [DryRun] würde setup-apps auf $($r.Latest.Version) aktualisieren" }
                elseif ($Interactive) { Start-SelfUpdateJob }
                elseif (Test-Path (Join-Path $ScriptDir '.git')) { Update-GitCheckout }
                else {
                    $staging = Stage-SelfUpdate $r.Latest
                    Start-SelfApply $staging $false
                    Show-SafeColorText "setup-apps $($r.Latest.Version) gestaged, wird nach Prozessende angewendet." -Color Ok
                }
            } elseif ($r.App.Type -eq 'git') { Update-GitFolder $r.App.GitFolder }
            else { Install-App $r.App $r.Latest $state }
        }
        catch { Show-SafeColorText "  FEHLER bei $($r.Name): $($_.Exception.Message)" -Color Error; $failed += $r.Name }
    }
    Write-Host ''
    if ($failed) { Show-SafeColorText "Fehlgeschlagen: $($failed -join ', ')" -Color Error; return $false }
    Show-SafeColorText 'Alles erledigt.' -Color Ok
    return $true
}

# --- Automatisch aktualisieren: eigener Task für den angemeldeten Benutzer ----
# Bewusst nicht als SYSTEM und nicht im RelaxedIT-Task: gleiche Einstellungen wie im
# Menü, und niemand bekommt über ein änderbares Skript mehr Rechte.
function Get-UpdateTaskName { return "setup-apps Update ($env:USERNAME)" }

function Register-UpdateTask {
    $file = Join-Path (Get-SelfInstallDir $ScriptDir) 'Setup-Apps.ps1'
    if (-not (Test-Path $file)) { $file = Join-Path $ScriptDir 'Setup-Apps.ps1' }
    # powershell.exe gibt es auf jedem Windows, pwsh nicht
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' `
        -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$file`" -Update -InstalledOnly -Log"
    $trigger = New-ScheduledTaskTrigger -Daily -At '12:00'
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 2)
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $who = New-ScheduledTaskPrincipal -UserId $me -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName (Get-UpdateTaskName) -Action $action -Trigger $trigger -Settings $settings -Principal $who `
        -Description 'setup-apps: installierte Portable Apps aktualisieren' -Force -ErrorAction Stop | Out-Null
}

function Unregister-UpdateTask {
    $task = Get-ScheduledTask -TaskName (Get-UpdateTaskName) -ErrorAction SilentlyContinue
    if ($task) { $task | Unregister-ScheduledTask -Confirm:$false -ErrorAction Stop }
}

function Get-UpdateTaskStatus {
    try {
        $task = Get-ScheduledTask -TaskName (Get-UpdateTaskName) -ErrorAction SilentlyContinue
        if (-not $task) { return 'aus' }
        $info = $task | Get-ScheduledTaskInfo -ErrorAction Stop
        switch ([long]$info.LastTaskResult) {
            267011 { return 'an, noch nicht gelaufen' }
            267009 { return 'an, läuft gerade' }
            0 { return "an, zuletzt $($info.LastRunTime.ToString('dd.MM. HH:mm')) ok" }
            default { return "an, zuletzt $($info.LastRunTime.ToString('dd.MM. HH:mm')) FEHLER (Code $_)" }
        }
    } catch { return 'unbekannt' }
}

# Ausgabe eines unbeaufsichtigten Laufs mitschreiben, ein Log pro Monat, 90 Tage
function Start-UpdateLog {
    try {
        $dir = Join-Path $CacheDir 'logs'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        Get-ChildItem $dir -Filter 'update-*.log' | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-90) } |
            Remove-Item -Force -ErrorAction SilentlyContinue
        Start-Transcript -Path (Join-Path $dir "update-$(Get-Date -Format 'yyyy-MM').log") -Append | Out-Null
    } catch { Write-Warning "Log nicht schreibbar: $($_.Exception.Message)" }
}

function Clear-Screen { try { Clear-Host } catch { Write-Host '' } }

function Wait-Enter { [void](Read-Host 'Weiter mit Enter') }

# Auswahl zum Ankreuzen: Nummern schalten um, i = installieren
function Select-Apps($rows) {
    $marked = @($rows | Where-Object { $_.Status -in 'fehlt', 'Update' } | ForEach-Object { $_.Nr })
    while ($true) {
        Clear-Screen
        Show-SafeColorText 'Apps auswählen' -Color Nav
        Write-Host ''
        Write-StatusTable $rows $marked
        Write-Host ''
        Write-Host '  Nummer(n) = an/aus (z.B. 1 3)   a = alle   n = keine   u = nur Updates/fehlende'
        Write-Host '  i = ausgewählte installieren    z = zurück'
        $in = (Read-Host 'Eingabe').Trim().ToLower()
        switch -Regex ($in) {
            '^z$|^$' { return @() }
            '^a$' { $marked = @($rows | ForEach-Object { $_.Nr }) }
            '^n$' { $marked = @() }
            '^u$' { $marked = @($rows | Where-Object { $_.Status -in 'fehlt', 'Update' } | ForEach-Object { $_.Nr }) }
            '^i$' { return @($rows | Where-Object { $marked -contains $_.Nr }) }
            default {
                foreach ($n in ($in -split '[,; ]+' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ })) {
                    if ($marked -contains $n) { $marked = @($marked | Where-Object { $_ -ne $n }) } else { $marked += $n }
                }
            }
        }
    }
}


# --- Neue Software per GitHub-Link aufnehmen ---------------------------------
# github.com-Link, owner/repo oder Releases-Link -> owner/repo
function Resolve-GitHubRepo([string]$value) {
    if (-not $value) { return $null }
    $value = $value.Trim()
    if ($value -match '^([\w.-]+)/([\w.-]+)$') { return "$($Matches[1])/$($Matches[2])" }
    if ($value -match '^https?://github\.com/([\w.-]+)/([\w.-]+?)(?:\.git)?(?:/.*)?$') {
        return "$($Matches[1])/$($Matches[2])"
    }
    return $null
}

# Portable Assets eines Releases, Windows/x64 zuerst, Installer/Checksums raus
function Get-PortableAssets($assets) {
    $ok = @($assets | Where-Object {
        $_.name -match '\.(zip|7z|tar\.gz|tar\.xz|tgz|exe)$' -and
        $_.name -notmatch '(?i)checksum|sha256|setup|installer|\binstall\b'
    })
    return @($ok | Sort-Object -Property @{ Expression = {
        $score = 0
        if ($_.name -match '(?i)win|windows') { $score += 4 }
        if ($_.name -match '(?i)x64|amd64|x86_64') { $score += 2 }
        if ($_.name -match '(?i)arm64|linux|macos|darwin|osx') { $score -= 4 }
        -$score
    } }, name)
}

# Asset-Dateiname -> Regex, die auch die nächste Version findet
function ConvertTo-AssetPattern([string]$assetName, [string]$version) {
    $name = $assetName
    $ver = ($version -replace '^v', '')
    if ($ver -and $name.Contains($ver)) {
        $parts = $name.Split([string[]]@($ver), [StringSplitOptions]::None)
        return (($parts | ForEach-Object { [regex]::Escape($_) }) -join '.*') + '$'
    }
    $pattern = [regex]::Escape($name)
    $pattern = ([regex]'\d+(\\.\d+)+').Replace($pattern, '.*', 1)
    return $pattern + '$'
}

function Add-SoftwareInteractive([string]$link) {
    if (-not $link) { $link = (Read-Host 'GitHub-Link einfügen (github.com/owner/repo)').Trim() }
    $repo = Resolve-GitHubRepo $link
    if (-not $repo) { Show-SafeColorText "Kein GitHub-Link erkannt: $link" -Color Error; return $null }
    Show-SafeColorText "Prüfe $repo ..." -Color Muted
    try {
        $info = Invoke-GitHubApi "https://api.github.com/repos/$repo"
        $rels = @(Invoke-GitHubApi "https://api.github.com/repos/$repo/releases?per_page=30" |
            Where-Object { -not $_.draft })
    } catch {
        Show-SafeColorText "GitHub nicht erreichbar oder Repo unbekannt: $repo ($($_.Exception.Message))" -Color Error
        return $null
    }
    # Kandidaten: neuestes Stable-Release und neuestes Pre-Release mit portablen Assets
    $choices = @()
    foreach ($wantPre in $false, $true) {
        foreach ($r in $rels) {
            if ([bool]$r.prerelease -ne $wantPre) { continue }
            $assets = @(Get-PortableAssets $r.assets)
            if ($assets.Count -eq 0) { continue }
            foreach ($a in $assets) {
                $choices += [pscustomobject]@{
                    Asset = $a; Tag = $r.tag_name
                    Channel = if ($wantPre) { 'pre' } else { 'stable' }
                }
            }
            break
        }
    }
    if ($choices.Count -eq 0) {
        Show-SafeColorText "Keine portablen Release-Assets (.zip/.7z/.tar/.exe) in $repo gefunden, nichts aufgenommen." -Color Error
        return $null
    }
    Write-Host ''
    for ($i = 0; $i -lt $choices.Count; $i++) {
        $c = $choices[$i]
        Write-Host ("  [{0}] {1}  ({2}, {3})" -f ($i + 1), $c.Asset.name, $c.Tag, $c.Channel)
    }
    $pick = (Read-Host 'Asset wählen [Enter = 1]').Trim()
    $idx = 0
    if ($pick -match '^\d+$' -and [int]$pick -ge 1 -and [int]$pick -le $choices.Count) { $idx = [int]$pick - 1 }
    elseif ($pick) { Show-SafeColorText 'Ungültige Auswahl, abgebrochen.' -Color Action; return $null }
    $choice = $choices[$idx]
    $defaultName = ($repo -split '/')[1]
    $name = (Read-Host "Name [Enter = $defaultName]").Trim()
    if (-not $name) { $name = $defaultName }
    $defaultExe = "$name.exe"
    $exe = (Read-Host "Programmdatei [Enter = $defaultExe]").Trim()
    if (-not $exe) { $exe = $defaultExe }
    $row = [pscustomobject][ordered]@{
        Name = $name; Type = 'github'; Source = $repo
        AssetPattern = ConvertTo-AssetPattern $choice.Asset.name (ConvertTo-Version $choice.Tag)
        Channel = $choice.Channel; TagFilter = ''; Exe = $exe
        Description = [string]$info.description
    }
    Write-Host ''
    Write-Host "  $($row.Name),github,$($row.Source),$($row.AssetPattern),$($row.Channel),,$($row.Exe),$($row.Description)"
    if (-not (Read-YesNo "In apps.local.csv aufnehmen?")) {
        Show-SafeColorText 'Abgebrochen, nichts geschrieben.' -Color Action; return $null
    }
    $existing = @()
    if (Test-Path $LocalList) { $existing = @(ConvertTo-AppRows (Get-Content $LocalList -Raw)) }
    if ($existing | Where-Object { $_.Name -eq $name }) {
        if (-not (Read-YesNo "$name steht schon in apps.local.csv. Ersetzen?")) {
            Show-SafeColorText 'Abgebrochen, nichts geschrieben.' -Color Action; return $null
        }
        $existing = @($existing | Where-Object { $_.Name -ne $name })
    }
    $all = @($existing | ForEach-Object {
        [pscustomobject][ordered]@{
            Name = $_.Name; Type = $_.Type; Source = $_.Source; AssetPattern = $_.AssetPattern
            Channel = $_.Channel; TagFilter = $_.TagFilter; Exe = $_.Exe; Description = $_.Description
        }
    }) + $row
    New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
    $all | Export-Csv -Path $LocalList -NoTypeInformation -Encoding UTF8
    Show-SafeColorText "Aufgenommen: $name ($repo) in $LocalList" -Color Ok
    return $row
}

# Eigene Weblisten verwalten (Menü [3] > [2])
function Show-CustomLists {
    while ($true) {
        Clear-Screen
        Show-SafeColorText 'Eigene Weblisten (applist.csv per Weblink)' -Color Nav
        Write-Host ''
        if ($script:CustomLists.Count -eq 0) { Show-SafeColorText '  (noch keine)' -Color Muted }
        for ($i = 0; $i -lt $script:CustomLists.Count; $i++) {
            $info = $script:CustomListInfo | Where-Object { $_.Url -eq $script:CustomLists[$i] } | Select-Object -First 1
            $extra = ''
            if ($info) {
                $extra = " ($($info.Rows.Count) Apps"
                if ($info.FromCache -and $info.Fetched) { $extra += ", Cache $($info.Fetched.ToString('dd.MM. HH:mm'))" }
                $extra += ')'
            }
            Write-Host "  [$($i + 1)] $($script:CustomLists[$i])$extra"
        }
        Write-Host ''
        Write-Host '  Weblink einfügen = Liste hinzufügen   -Nummer = entfernen   Enter = zurück'
        $in = (Read-Host 'Eingabe').Trim()
        if (-not $in) { return }
        if ($in -match '^-(\d+)$') {
            $n = [int]$Matches[1]
            if ($n -ge 1 -and $n -le $script:CustomLists.Count) {
                $gone = $script:CustomLists[$n - 1]
                $script:CustomLists = @($script:CustomLists | Where-Object { $_ -ne $gone })
                $cfgUrl = if ($config -and $config.PSObject.Properties['ListUrl']) { $config.ListUrl } else { $ListUrl }
                Save-Config $AppDir $cfgUrl $script:CustomLists
                Show-SafeColorText "Entfernt: $gone" -Color Action
            }
            Wait-Enter
        } else {
            [void](Add-CustomList $in)
            Wait-Enter
        }
    }
}

# --- Config bearbeiten: .env im json-config-editor ---------------------------
# Beispiel-Datei (.example.env/.env.example, Defaults) und echte .env dürfen in
# verschiedenen Ordnern liegen: Beispiel im Repo/Programmordner, .env in der
# Config (-ConfigDir). Kopiert wird nur, wenn die .env fehlt, nie überschrieben.
function Expand-EnvPathVars([string]$value) {
    if (-not $value) { return $value }
    $v = $value.Trim().Trim('"').Trim()
    $v = [regex]::Replace($v, '\$env:([A-Za-z_][A-Za-z0-9_]*)|\$\{([A-Za-z_][A-Za-z0-9_]*)\}', {
        param($m)
        $name = if ($m.Groups[1].Success) { $m.Groups[1].Value } else { $m.Groups[2].Value }
        $found = [Environment]::GetEnvironmentVariable($name)
        if ($null -eq $found) { return $m.Value }
        return $found
    }, 'IgnoreCase')
    return [Environment]::ExpandEnvironmentVariables($v)
}

function Get-EnvExampleIn([string]$dir) {
    foreach ($name in '.example.env', '.env.example') {
        $candidate = Join-Path $dir $name
        if (Test-Path $candidate) { return $candidate }
    }
    return $null
}

# Pfad (.env, Beispiel-Datei oder Ordner) + optionaler Zielordner -> Beispiel/.env.
# Error gesetzt = nichts anfassen, Meldung zeigen, Exit 1.
function Resolve-EnvConfigPath([string]$path, [string]$targetDir) {
    $full = Expand-EnvPathVars $path
    $target = Expand-EnvPathVars $targetDir
    $example = $null
    $user = $null
    if (Test-Path $full -PathType Container) {
        $example = Get-EnvExampleIn $full
        $user = if ($target) { Join-Path $target '.env' } else { Join-Path $full '.env' }
    } else {
        $leaf = Split-Path -Leaf $full
        $dir = Split-Path -Parent $full
        if ($leaf -in '.example.env', '.env.example') {
            if (Test-Path $full) { $example = $full }
            $user = if ($target) { Join-Path $target '.env' } else { Join-Path $dir '.env' }
        } elseif ($leaf -eq '.env') {
            $example = Get-EnvExampleIn $dir
            $user = if ($target) { Join-Path $target '.env' } else { $full }
        } else {
            return [pscustomobject]@{ Example = $null; User = $null
                Error = "Keine .env-Datei: $full (erwartet .env, .example.env, .env.example oder ein Ordner damit)" }
        }
    }
    if (-not $example -and -not (Test-Path $user)) {
        return [pscustomobject]@{ Example = $null; User = $user
            Error = "Weder .example.env/.env.example noch .env gefunden: $full" }
    }
    return [pscustomobject]@{ Example = $example; User = $user; Error = $null }
}

# Reine Kopier-Entscheidung: copy = Beispiel kopieren, keep = .env ist da, missing = beides fehlt
function Get-EnvCopyDecision([bool]$exampleExists, [bool]$userExists) {
    if ($userExists) { return 'keep' }
    if ($exampleExists) { return 'copy' }
    return 'missing'
}

# Installierter json-config-editor über die Junction. Problem gesetzt = nicht startbar.
# Unter 0.6.0 kann der Editor kein .env, das wäre ein JSON-Fehler statt Hilfe.
function Get-ConfigEditorExe {
    $exe = Join-Path $AppDir 'json-config-editor\JsonConfigEditor.exe'
    if (-not (Test-Path $exe)) {
        return [pscustomobject]@{ Exe = $exe; Version = $null; Problem = 'json-config-editor ist nicht installiert' }
    }
    $version = $null
    try { $version = [Diagnostics.FileVersionInfo]::GetVersionInfo($exe).FileVersion } catch { }
    if ($version -and (Compare-Version $version '0.6.0') -lt 0) {
        return [pscustomobject]@{ Exe = $exe; Version = $version
            Problem = "json-config-editor $version kann noch kein .env (ab 0.6.0)" }
    }
    return [pscustomobject]@{ Exe = $exe; Version = $version; Problem = $null }
}

function Invoke-ConfigEditor([string]$path, [string]$targetDir, [bool]$askInstall) {
    $resolved = Resolve-EnvConfigPath $path $targetDir
    if ($resolved.Error) {
        Show-SafeColorText $resolved.Error -Color Error
        return $false
    }
    $decision = Get-EnvCopyDecision ([bool]$resolved.Example) (Test-Path $resolved.User)
    if ($decision -eq 'copy') {
        if ($DryRun) {
            Write-Host "  [DryRun] würde $($resolved.Example) nach $($resolved.User) kopieren"
        } else {
            $userDir = Split-Path -Parent $resolved.User
            if ($userDir -and -not (Test-Path $userDir)) { New-Item -ItemType Directory -Path $userDir -Force | Out-Null }
            Copy-Item $resolved.Example $resolved.User
            Show-SafeColorText "Angelegt aus Beispiel: $($resolved.User)" -Color Ok
        }
    }

    $editor = Get-ConfigEditorExe
    if ($editor.Problem -and $askInstall -and -not $DryRun) {
        if (Read-YesNo "$($editor.Problem). Jetzt installieren/aktualisieren?") {
            $row = @($script:MenuRows | Where-Object { $_.Name -eq 'json-config-editor' })
            if ($row.Count -gt 0) {
                [void](Invoke-Install $row $script:MenuState)
                Update-MenuRows
                $editor = Get-ConfigEditorExe
            } else {
                Show-SafeColorText 'json-config-editor steht nicht in der App-Liste (Online-Liste alt?).' -Color Error
            }
        }
    }
    $arguments = if ($resolved.Example) { "--base `"$($resolved.Example)`" --user `"$($resolved.User)`"" }
                 else { "`"$($resolved.User)`"" }
    if ($DryRun) {
        Write-Host "  [DryRun] würde starten: $($editor.Exe) $arguments"
        if ($editor.Problem) { Show-SafeColorText "  $($editor.Problem) - nächster Schritt: .\Setup-Apps.ps1 -Install json-config-editor" -Color Action }
        return (-not $editor.Problem)
    }
    if ($editor.Problem) {
        Show-SafeColorText "$($editor.Problem)." -Color Error
        Show-SafeColorText 'Nächster Schritt: .\Setup-Apps.ps1 -Install json-config-editor' -Color Action
        return $false
    }
    Start-Process $editor.Exe -ArgumentList $arguments
    Show-SafeColorText "Editor gestartet: $($resolved.User)" -Color Ok
    return $true
}

# --- .env-Dateien finden und vorschlagen ------------------------------------
# Gesucht wird in den Programmordnern (nur aktuelle Version über die Junction,
# keine alten Versionsordner), den Git-Ordnern, %APPDATA%\<Programm> und
# setup-apps-Config, max. 3 Ebenen tief, ohne Cache und ohne .git.
function Get-EnvFindState([bool]$hasEnv, [bool]$hasExample) {
    if ($hasEnv -and $hasExample) { return 'beides' }
    if ($hasEnv) { return '.env vorhanden' }
    if ($hasExample) { return 'nur Beispiel' }
    return $null
}

function Test-EnvSearchSkip([string]$name) {
    return ($name -in '.git', '.hg', '.svn', 'setup-apps-Cache')
}

# Ebenen unter dem Startordner: Startordner selbst = 0, daneben = 1, -1 = nicht darunter
function Get-EnvRelativeDepth([string]$root, [string]$path) {
    if (-not $root -or -not $path) { return -1 }
    $r = $root.TrimEnd('\'); $p = $path.TrimEnd('\')
    if ($p -ieq $r) { return 0 }
    if (-not $p.StartsWith("$r\", [StringComparison]::OrdinalIgnoreCase)) { return -1 }
    return @(($p.Substring($r.Length + 1)) -split '\\' | Where-Object { $_ }).Count
}

function Test-EnvDepthOk([string]$root, [string]$path, [int]$max = 3) {
    $d = Get-EnvRelativeDepth $root $path
    return ($d -ge 0 -and $d -le $max)
}

# Funde aus mehreren Startordnern zusammenführen: gleicher Ordner = ein Eintrag,
# .example.env gewinnt gegen .env.example, Pfad-Anzeige in $env:-Form.
function Merge-EnvFinds($finds, $roots) {
    $by = @{}; $order = New-Object Collections.ArrayList
    foreach ($f in @($finds)) {
        if (-not $f -or -not $f.Dir) { continue }
        $k = $f.Dir.TrimEnd('\').ToLowerInvariant()
        if ($by.ContainsKey($k)) {
            $e = $by[$k]
            $e.HasEnv = [bool]($e.HasEnv -or $f.HasEnv)
            if ($f.Example -and (-not $e.Example -or (Split-Path $f.Example -Leaf) -eq '.example.env')) { $e.Example = $f.Example }
            $e.HasExample = [bool]$e.Example
        } else {
            $e = [pscustomobject]@{ Name = $f.Name; Dir = $f.Dir; HasEnv = [bool]$f.HasEnv
                HasExample = [bool]$f.HasExample; Example = $f.Example; State = $null; Display = $null }
            $by[$k] = $e; [void]$order.Add($e)
        }
    }
    foreach ($e in $order) {
        $e.State = Get-EnvFindState $e.HasEnv $e.HasExample
        $e.Display = ConvertTo-EnvPath $e.Dir $roots
    }
    return @($order | Sort-Object Name, Dir)
}

# Startordner der Suche. Git-Ordner zuerst, damit ihr Name bei Duplikaten gewinnt.
function Get-EnvSearchRoots($appNames) {
    $roots = New-Object Collections.ArrayList; $seen = @{}
    $add = {
        param($name, $dir)
        if ($name -and $dir -and (Test-Path $dir -PathType Container)) {
            $k = $dir.TrimEnd('\').ToLowerInvariant()
            if (-not $seen.ContainsKey($k)) {
                $seen[$k] = $true
                [void]$roots.Add([pscustomobject]@{ Name = $name; Dir = $dir })
            }
        }
    }
    foreach ($g in @($script:GitFolders)) {
        $name = if ($g.Name) { $g.Name } else { Get-GitFolderName $g.Repo }
        try { & $add $name (Resolve-EnvPath $g.Path $null) }
        catch { Show-SafeColorText "  Git-Ordner $name übersprungen: $($_.Exception.Message)" -Color Muted }
    }
    # Programm-Unterordner: nur Junctions (aktuelle Version), keine Versionsordner
    $junctionNames = @()
    foreach ($d in @(Get-ChildItem $AppDir -Directory -Force -ErrorAction SilentlyContinue)) {
        if (-not ($d.Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        if (Test-EnvSearchSkip $d.Name -or $d.Name -eq 'setup-apps-Config') { continue }
        $junctionNames += $d.Name
        & $add $d.Name $d.FullName
    }
    # Apps aus der Liste über ihre Junction (setup-apps selbst liegt flach daneben)
    foreach ($name in @($appNames)) { & $add $name (Join-Path $AppDir $name) }
    # %APPDATA%\<Programm> für alles, was oben schon einen Namen hat
    if ($env:APPDATA) {
        $names = @(@($appNames) + $junctionNames + @($roots | ForEach-Object { $_.Name }) | Select-Object -Unique)
        foreach ($name in $names) { & $add $name (Join-Path $env:APPDATA $name) }
    }
    & $add 'setup-apps-Config' $SharedConfigDir
    return @($roots)
}

function Find-EnvConfigsIn([string]$name, [string]$root, [string]$dir) {
    $out = @()
    $hasEnv = Test-Path (Join-Path $dir '.env') -PathType Leaf
    $example = Get-EnvExampleIn $dir
    if ($hasEnv -or $example) {
        $out += [pscustomobject]@{ Name = $name; Dir = $dir; HasEnv = [bool]$hasEnv
            HasExample = [bool]$example; Example = $example; State = $null; Display = $null }
    }
    if (-not (Test-EnvDepthOk $root $dir 2)) { return $out }
    foreach ($sub in @(Get-ChildItem $dir -Directory -Force -ErrorAction SilentlyContinue)) {
        if (Test-EnvSearchSkip $sub.Name) { continue }
        # verschachtelte Junctions nicht verfolgen: keine Schleifen, keine Alt-Versionen
        if ($sub.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        $out += @(Find-EnvConfigsIn $name $root $sub.FullName)
    }
    return $out
}

function Get-EnvConfigFinds($appNames) {
    $finds = @()
    foreach ($r in @(Get-EnvSearchRoots $appNames)) {
        $finds += @(Find-EnvConfigsIn $r.Name $r.Dir $r.Dir)
    }
    return @(Merge-EnvFinds $finds $null)
}

function Write-EnvConfigFinds($finds) {
    foreach ($f in @($finds)) {
        Show-SafeColorText -Segments @(
            @{ Text = "  $($f.Name)"; Color = 'Text' }
            @{ Text = "  ($($f.State))  "; Color = 'Action' }
            @{ Text = $f.Display; Color = 'Muted' }
        )
    }
}

# Vorschlagsliste zur Auswahl, [m] = Pfad von Hand. Eine Implementierung für
# Menü [2] > [4], Einstellungen [5] > [5] und -Config ohne Pfad.
function Show-EnvConfigList([bool]$askInstall, [bool]$wait, [string]$targetDir) {
    $appNames = if ($script:MenuApps) { @($script:MenuApps | ForEach-Object { $_.Name }) } else { @() }
    $finds = @(Get-EnvConfigFinds $appNames)
    Clear-Screen
    Show-SafeColorText 'Config bearbeiten (.env) - gefunden:' -Color Nav
    Write-Host ''
    if ($finds.Count -eq 0) {
        Show-SafeColorText '  (nichts gefunden in Programmordnern, Git-Ordnern, %APPDATA% und setup-apps-Config)' -Color Muted
        Write-Host ''
    }
    $items = @()
    for ($i = 0; $i -lt $finds.Count; $i++) {
        $f = $finds[$i]
        $items += New-MenuItem "$($i + 1)" "$($f.Name) ($($f.State))" "  $($f.Display)"
    }
    $items += New-MenuItem 'm' 'Pfad manuell eingeben'
    $items += New-MenuItem 'z' 'Zurück' '' 'Muted' 'Muted'
    $choice = Invoke-CursorMenu 'ConfigListe' $items
    $result = $true
    if ($choice -in 'z', 'q', '') {
        # zurück ist kein Fehler
    } elseif ($choice -eq 'm') {
        Write-Host ''
        Write-Host 'Pfad zur .env, zur .example.env/.env.example oder zum Ordner damit:'
        $path = (Read-Host '  Pfad').Trim()
        if ($path) {
            $target = $targetDir
            if (-not $target) {
                Write-Host 'Zielordner für die echte .env, wenn sie woanders liegen soll (Enter = daneben):'
                $target = (Read-Host '  Zielordner').Trim()
            }
            $result = Invoke-ConfigEditor $path $target $askInstall
        }
    } else {
        $f = $finds[[int]$choice - 1]
        $path = if ($f.Example) { $f.Example } else { Join-Path $f.Dir '.env' }
        $result = Invoke-ConfigEditor $path $targetDir $askInstall
    }
    if ($wait) { Wait-Enter }
    return $result
}

function Invoke-MenuConfigEditor {
    [void](Show-EnvConfigList $true $true '')
}

# Installiertes Programm starten, Exe über die Junction (aktuelle Version)
function Show-StartProgramMenu {
    $rows = @($script:MenuRows | Where-Object { $_.Installiert -and $_.App.Type -ne 'git' -and -not (Test-SelfApp $_.App) })
    Clear-Screen
    Show-SafeColorText 'Programm starten:' -Color Nav
    Write-Host ''
    if ($rows.Count -eq 0) {
        Show-SafeColorText '  (noch nichts installiert)' -Color Muted
        Wait-Enter
        return
    }
    $items = @()
    for ($i = 0; $i -lt $rows.Count; $i++) {
        $items += New-MenuItem "$($i + 1)" $rows[$i].Name "  ($($rows[$i].Installiert))"
    }
    $items += New-MenuItem 'z' 'Zurück' '' 'Muted' 'Muted'
    $choice = Invoke-CursorMenu 'Starten' $items
    if ($choice -in 'z', 'q', '') { return }
    $row = $rows[[int]$choice - 1]
    $base = Join-Path $AppDir $row.Name
    $exe = Find-AppExe $row.App $base
    if (-not $exe) {
        Show-SafeColorText "$($row.Name): Programmdatei '$($row.App.Exe)' nicht gefunden in $base - Installation nötig ([2] > [1])." -Color Error
        Wait-Enter
        return
    }
    if ($script:DryRun) {
        Write-Host "  [DryRun] würde starten: $exe"
    } else {
        Start-Process $exe -WorkingDirectory $base
        Show-SafeColorText "Gestartet: $($row.Name) ($exe)" -Color Ok
    }
    Wait-Enter
}

# --- Menü, max. 7 Einträge je Ebene ------------------------------------------
# Hauptmenü: [1] Updates, [2] Apps, [3] Software & Listen, [4] Status,
# [5] Einstellungen, [6] Wartung, [q] Beenden.
function Write-MenuHeader([string]$breadcrumb) {
    Clear-Screen
    Show-SafeColorText '==========================================================' -Color Nav
    Show-SafeColorText -Segments @(@{ Text = '  setup-apps'; Color = 'Nav' }, @{ Text = '  -  Portable Apps in '; Color = 'Text' }, @{ Text = $AppDir; Color = 'Muted' })
    if ($breadcrumb) { Show-SafeColorText "  setup-apps > $breadcrumb" -Color Nav }
    Write-ListInfo
    Show-SafeColorText '==========================================================' -Color Nav
    Write-Host ''
    [void](Receive-SelfUpdateJob)
    Write-StatusTable $script:MenuRows $null
    if ($script:SelfError) {
        Show-SafeColorText "  Selbst-Update fehlgeschlagen: $script:SelfError (Log: setup-apps-Cache\self-update.log)" -Color Error
    }
    if ($script:SelfStaged) {
        Show-SafeColorText "  setup-apps $($script:SelfStaged.Version) bereit: [6] Wartung > [2] anwenden + neu starten" -Color Action
    } elseif ($script:SelfJob) {
        Show-SafeColorText '  setup-apps-Update wird im Hintergrund geladen ...' -Color Muted
    }
    Write-Host ''
}

function Update-MenuRows {
    $script:MenuRows = @(Get-StatusRows $script:MenuApps $script:MenuState)
}

function Invoke-MenuInstall($sel) {
    if (@($sel).Count -eq 0) { return }
    [void](Invoke-Install @($sel) $script:MenuState)
    if (-not $script:DryRun) { Update-MenuRows }
    [void](Invoke-Optimization $script:MenuApps $script:MenuState $true)
    Wait-Enter
}

function Invoke-MenuAddSoftware {
    $added = Add-SoftwareInteractive ''
    if ($added) {
        $script:MenuApps = Import-AppList
        Update-MenuRows
        $sel = @($script:MenuRows | Where-Object { $_.Name -eq $added.Name })
        if ($sel.Count -gt 0 -and (Read-YesNo "$($added.Name) jetzt installieren?")) {
            [void](Invoke-Install $sel $script:MenuState)
            if (-not $script:DryRun) { Update-MenuRows }
        }
    }
    Wait-Enter
}

function Invoke-MenuEditLocal {
    if (-not (Test-Path $LocalList)) {
        $header = (Get-Content $RepoList -TotalCount 1 -ErrorAction SilentlyContinue)
        if (-not $header) { $header = 'Name,Type,Source,AssetPattern,Channel,TagFilter,Exe,Description' }
        Set-Content -Path $LocalList -Value $header -Encoding UTF8
    }
    Start-Process notepad.exe -ArgumentList "`"$LocalList`"" -Wait
    $script:MenuApps = Import-AppList
    Update-MenuRows
}

function Invoke-MenuConfigure {
    [void](Invoke-FirstStart (Read-Config))
    Show-SafeColorText 'Bitte setup-apps neu starten, damit die Einstellungen greifen.' -Color Action
    Wait-Enter
    $script:MenuExit = $true
}

function Show-AppsMenu {
    while (-not $script:MenuExit) {
        Write-MenuHeader 'Apps'
        $choice = Invoke-CursorMenu 'Apps' @(
            (New-MenuItem '1' 'Apps auswählen und installieren')
            (New-MenuItem '2' 'Alle installieren / neu verknüpfen')
            (New-MenuItem '3' 'Programm starten')
            (New-MenuItem '4' 'Config bearbeiten (.env)' ' (Vorschläge)')
            (New-MenuItem 'z' 'Zurück' '' 'Muted' 'Muted')
        )
        switch ($choice) {
            '1' { Invoke-MenuInstall @(Select-Apps $script:MenuRows) }
            '2' {
                if ((Read-YesNo 'Wirklich alle installieren?')) {
                    Invoke-MenuInstall $script:MenuRows
                }
            }
            '3' { Show-StartProgramMenu }
            '4' { Invoke-MenuConfigEditor }
            { $_ -in 'z', 'q', '' } { return }
            default { Show-SafeColorText "Unbekannte Auswahl: $choice" -Color Error; Start-Sleep -Seconds 1 }
        }
    }
}

function Show-SoftwareMenu {
    while (-not $script:MenuExit) {
        Write-MenuHeader 'Software & Listen'
        $choice = Invoke-CursorMenu 'Software' @(
            (New-MenuItem '1' 'Neue Software hinzufügen' ' (GitHub-Link einfügen)')
            (New-MenuItem '2' 'Eigene Weblisten verwalten' " ($($script:CustomLists.Count))")
            (New-MenuItem '3' 'Eigene Apps bearbeiten' ' (apps.local.csv)')
            (New-MenuItem '4' 'Online-Liste / Einrichtung ändern')
            (New-MenuItem '5' 'Git-Ordner verwalten' " ($($script:GitFolders.Count))")
            (New-MenuItem 'z' 'Zurück' '' 'Muted' 'Muted')
        )
        switch ($choice) {
            '1' { Invoke-MenuAddSoftware }
            '2' { Show-CustomLists; $script:MenuApps = Import-AppList; Update-MenuRows }
            '3' { Invoke-MenuEditLocal }
            '4' { Invoke-MenuConfigure }
            '5' { Show-GitFolders; Update-MenuRows }
            { $_ -in 'z', 'q', '' } { return }
            default { Show-SafeColorText "Unbekannte Auswahl: $choice" -Color Error; Start-Sleep -Seconds 1 }
        }
    }
}

function Show-SettingsMenu {
    while (-not $script:MenuExit) {
        Write-MenuHeader 'Einstellungen'
        $dry = if ($script:DryRun) { New-MenuItem '1' 'Probelauf (DryRun): ' 'AN' 'Nav' 'Text' 'Action' } else { New-MenuItem '1' 'Probelauf (DryRun): ' 'aus' 'Nav' 'Text' 'Muted' }
        $lnk = if ($script:NoShortcut) { New-MenuItem '2' 'Startmenü-Verknüpfungen: ' 'aus' 'Nav' 'Text' 'Action' } else { New-MenuItem '2' 'Startmenü-Verknüpfungen: ' 'an' 'Nav' 'Text' 'Ok' }
        $choice = Invoke-CursorMenu 'Einstellungen' @(
            $dry
            $lnk
            (New-MenuItem '3' 'Versionen je App behalten: ' "$Keep" 'Nav' 'Text' 'Text')
            (New-MenuItem '4' 'Zielordner / Einrichtung ändern')
            (New-MenuItem '5' 'Config bearbeiten (.env)' ' (Vorschläge, wie [2] > [4])')
            (New-MenuItem 'z' 'Zurück' '' 'Muted' 'Muted')
        )
        switch ($choice) {
            '1' { $script:DryRun = -not $script:DryRun }
            '2' { $script:NoShortcut = -not $script:NoShortcut; if (-not $script:NoShortcut) { Set-ScriptShortcut } }
            '3' {
                $k = Read-Host "Wie viele Versionen je App behalten? (Enter = $Keep)"
                if ($k -match '^\d+$' -and [int]$k -ge 1) { $script:Keep = [int]$k }
            }
            '4' { Invoke-MenuConfigure }
            '5' { Invoke-MenuConfigEditor }
            { $_ -in 'z', 'q', '' } { return }
            default { Show-SafeColorText "Unbekannte Auswahl: $choice" -Color Error; Start-Sleep -Seconds 1 }
        }
    }
}

function Show-MaintenanceMenu {
    while (-not $script:MenuExit) {
        Write-MenuHeader 'Wartung'
        $self = if ($script:SelfStaged) { New-MenuItem '2' 'setup-apps-Update anwenden + neu starten' " ($($script:SelfStaged.Version))" 'Action' 'Text' 'Action' }
                elseif ($script:SelfJob) { New-MenuItem '2' 'setup-apps-Update lädt im Hintergrund' ' ...' 'Nav' 'Muted' 'Muted' }
                else { New-MenuItem '2' 'setup-apps selbst aktualisieren' ' (Release-Paket, Hintergrund)' }
        $taskStatus = Get-UpdateTaskStatus
        $choice = Invoke-CursorMenu 'Wartung' @(
            (New-MenuItem '1' 'Alte Versionen aufräumen' " (behalten: $Keep)")
            $self
            (New-MenuItem '3' 'Ordner öffnen' " $AppDir")
            (New-MenuItem '4' 'Optimierung prüfen' ' (Junction/Verknüpfungen)')
            (New-MenuItem '5' 'Automatisch aktualisieren' " ($taskStatus)")
            (New-MenuItem 'z' 'Zurück' '' 'Muted' 'Muted')
        )
        switch ($choice) {
            '1' { Invoke-Prune $script:MenuApps $script:MenuState; Wait-Enter }
            '2' {
                if ($script:SelfStaged) {
                    Start-SelfApply $script:SelfStaged.Staging $true
                    $script:MenuExit = $true
                    Show-SafeColorText 'Neustart läuft ...' -Color Nav
                } elseif ($script:SelfJob) {
                    Show-SafeColorText 'Update lädt noch im Hintergrund.' -Color Muted; Wait-Enter
                } else { Start-SelfUpdateJob; Wait-Enter }
            }
            '3' { Start-Process explorer.exe -ArgumentList "`"$AppDir`"" }
            '4' { if (-not (Invoke-Optimization $script:MenuApps $script:MenuState $true)) { Show-SafeColorText 'Alles optimal: Programme da, Junctions und Verknüpfungen aktuell.' -Color Ok }; Wait-Enter }
            '5' {
                try {
                    if ($script:Elevated) { Show-SafeColorText 'Bitte als normaler Benutzer einrichten, sonst läuft der Task unter dem Admin-Konto.' -Color Action }
                    elseif ($taskStatus -eq 'aus') { Register-UpdateTask; Show-SafeColorText 'Eingeschaltet: täglich 12:00, nur installierte Apps. Verpasste Läufe werden nachgeholt.' -Color Ok }
                    else { Unregister-UpdateTask; Show-SafeColorText 'Ausgeschaltet.' -Color Ok }
                } catch { Show-SafeColorText "Hat nicht geklappt: $($_.Exception.Message)" -Color Error }
                Wait-Enter
            }
            { $_ -in 'z', 'q', '' } { return }
            default { Show-SafeColorText "Unbekannte Auswahl: $choice" -Color Error; Start-Sleep -Seconds 1 }
        }
    }
}

function Show-Menu($apps, $state) {
    $script:MenuApps = $apps
    $script:MenuState = $state
    $script:MenuExit = $false
    Update-MenuRows
    if (Invoke-Optimization $script:MenuApps $script:MenuState $true) { Wait-Enter }
    while (-not $script:MenuExit) {
        Write-MenuHeader ''
        if ($script:SelfStaged -and $script:SelfPrompted -ne $script:SelfStaged.Version) {
            $script:SelfPrompted = $script:SelfStaged.Version
            if ((Read-YesNo "setup-apps $($script:SelfStaged.Version) bereit - anwenden + neu starten?")) {
                Start-SelfApply $script:SelfStaged.Staging $true
                Show-SafeColorText 'Neustart läuft ...' -Color Nav
                return
            }
        }
        $nUpd = @($script:MenuRows | Where-Object { $_.Status -in 'fehlt', 'Update' }).Count
        $upd = if ($nUpd -gt 0) { New-MenuItem '1' 'Updates + fehlende installieren' " ($nUpd)" 'Action' 'Text' 'Action' }
               else { New-MenuItem '1' 'Updates + fehlende installieren' " ($nUpd)" 'Muted' 'Muted' 'Muted' }
        $choice = Invoke-CursorMenu 'Haupt' @(
            $upd
            (New-MenuItem '2' 'Apps' ' >')
            (New-MenuItem '3' 'Software & Listen' ' >')
            (New-MenuItem '4' 'Status neu prüfen')
            (New-MenuItem '5' 'Einstellungen' ' >')
            (New-MenuItem '6' 'Wartung' ' >')
            (New-MenuItem 'q' 'Beenden' '' 'Muted' 'Muted')
        )
        switch ($choice) {
            '1' {
                $sel = @($script:MenuRows | Where-Object { $_.Status -in 'fehlt', 'Update' })
                if ($sel.Count -eq 0) { Show-SafeColorText 'Alles aktuell.' -Color Ok; Wait-Enter }
                else { Invoke-MenuInstall $sel }
            }
            '2' { Show-AppsMenu }
            '3' { Show-SoftwareMenu }
            '4' { Update-MenuRows }
            '5' { Show-SettingsMenu }
            '6' { Show-MaintenanceMenu }
            { $_ -in 'q', 'z' } { return }
            default { Show-SafeColorText "Unbekannte Auswahl: $choice" -Color Error; Start-Sleep -Seconds 1 }
        }
    }
}

# --- Ablauf ------------------------------------------------------------------
if ($InstallTask -or $RemoveTask) {
    if ($script:Elevated) { Show-SafeColorText 'Bitte als normaler Benutzer aufrufen, sonst läuft der Task unter dem Admin-Konto.' -Color Error; exit 1 }
    if ($RemoveTask) { Unregister-UpdateTask } else { Register-UpdateTask }
    Show-SafeColorText "Automatisch aktualisieren: $(Get-UpdateTaskStatus)" -Color Ok
    return
}
if ($Log) { Start-UpdateLog }
# Liste laden und Apps prüfen dauert, bis dahin soll das Fenster nicht leer wirken
if ($Interactive) {
    Show-SafeColorText '==========================================================' -Color Nav
    Show-SafeColorText -Segments @(@{ Text = '  setup-apps'; Color = 'Nav' }, @{ Text = " $script:Version wird gestartet ..."; Color = 'Text' })
    Show-SafeColorText '==========================================================' -Color Nav
}
Show-PendingSelfUpdate
if ($SelfUpdate) {
    Invoke-SelfUpdate
    if ($script:SelfFailed) { exit 2 }
    return
}
if ($AddList) { [void](Add-CustomList $AddList) }
if ($AddGit -or $GitPath) {
    if (-not $GitPath) { Show-SafeColorText '-AddGit braucht -GitPath <pfad>.' -Color Error; exit 1 }
    try { [void](Add-GitFolder $AddGit $GitPath $GitName $GitBranch) }
    catch { Show-SafeColorText $_.Exception.Message -Color Error; exit 2 }
    if (-not ($Update -or $All -or $List)) { return }
}

# -Config: nur .env kopieren (falls nötig) und Editor starten, keine Liste laden.
# Ohne Pfad: .env-Dateien suchen und vorschlagen, nicht-interaktiv nur auflisten.
if ($script:EnvConfigPath -and -not $script:EnvConfigRequested) {
    Show-SafeColorText "Pfad ohne -Config: $($script:EnvConfigPath) (gemeint war wohl -Config $($script:EnvConfigPath))" -Color Error
    exit 1
}
if ($script:EnvConfigRequested) {
    if ($script:EnvConfigPath) {
        if (Invoke-ConfigEditor $script:EnvConfigPath $script:EnvConfigDir $false) { return }
        exit 1
    }
    if ($script:InputRedirected) {
        $finds = @(Get-EnvConfigFinds @())
        if ($finds.Count -eq 0) {
            Show-SafeColorText 'Keine .env oder Beispiel-Datei gefunden (Programmordner, Git-Ordner, %APPDATA%, setup-apps-Config).' -Color Error
            Show-SafeColorText 'Mit Pfad geht es direkt: .\Setup-Apps.ps1 -Config <pfad>' -Color Action
            exit 1
        }
        Show-SafeColorText 'Config-Dateien (.env) gefunden:' -Color Nav
        Write-EnvConfigFinds $finds
        return
    }
    if (Show-EnvConfigList $false $false $script:EnvConfigDir) { return }
    exit 1
}

$apps  = Import-AppList
$state = Get-State
if (-not $List) { Invoke-Housekeeping }

# Skript-Eintrag im Startmenü pflegen (nicht bei -List/-Prune, die nichts ändern)
if (-not $List -and -not $Prune) { Set-ScriptShortcut }

if ($Prune) { if (-not (Invoke-Prune $apps $state)) { exit 2 }; return }

# ohne Parameter -> Menü
if ($Interactive) { Show-Menu $apps $state; return }

Write-ListInfo

if ($Add) {
    if ($script:Elevated) { Show-SafeColorText '-Add braucht Rückfragen und läuft nur als normaler Benutzer.' -Color Error; exit 1 }
    $added = Add-SoftwareInteractive $Add
    if (-not $added) { exit 2 }
    $apps = Import-AppList
    Write-ListInfo
    $rows = @(Get-StatusRows $apps $state)
    Write-StatusTable $rows $null
    $sel = @($rows | Where-Object { $_.Name -eq $added.Name })
    if ($sel.Count -gt 0 -and (Read-YesNo "$($added.Name) jetzt installieren?")) {
        if (-not (Invoke-Install $sel $state)) { exit 2 }
    }
    return
}

$rows = @(Get-StatusRows $apps $state)
Write-StatusTable $rows $null
Write-Host ''
if ($List) { return }
if ($Check) {
    if (-not (Invoke-Optimization $apps $state (-not $script:Elevated))) {
        Show-SafeColorText 'Alles optimal: Programme da, Junctions und Verknüpfungen aktuell.' -Color Ok
    }
    return
}
# -AddList allein nimmt nur die Liste auf und zeigt den Status, installiert nichts
if (($AddList -or $AddGit -or $GitPath) -and -not ($Update -or $All -or $Install)) { return }

$selected = @()
$unknown = @()
if ($Install) {
    foreach ($n in $Install) {
        $hit = $rows | Where-Object { $_.Name -eq $n }
        if ($hit) { $selected += $hit } else { Write-Warning "Unbekannt: $n"; $unknown += $n }
    }
} elseif ($All) {
    $selected = $rows
} else {
    $selected = @(Select-UpdateRows $rows $InstalledOnly)
}

if (-not (Invoke-Install $selected $state) -or $unknown) { exit 2 }
[void](Invoke-Optimization $apps $state $false)
