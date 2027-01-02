# setup-apps

Install and update portable apps from GitHub releases, no admin rights needed.
Simple CSV list, text menu, PowerShell.

**Website:** https://josy1024.github.io/setup-apps/

**Easy installation** (PowerShell, no admin, no git):

```powershell
irm https://raw.githubusercontent.com/josy1024/setup-apps/main/install.ps1 | iex
```

> Upgrading from a version before 1.1.0? Run the install line above once, or
> `-SelfUpdate` in the old version, before using menu updates or an elevated
> `-Update` task. Old versions do not know the setup-apps row in `apps.csv`
> yet and would install it as a normal app next to the flat install instead
> of updating it. From 1.1.0 on, self-update is staged with restart.


That downloads the package ZIP from the latest release, installs to
`C:\Setup\app\setup-apps` and starts the menu.

- **User only:** refuses to run elevated unless you pass `-AllowElevated`, and
  never runs as SYSTEM. Everything lands in a folder you own plus your own Start menu, including
  a **Setup-Apps Script** entry for the script itself.
- **One list:** a CSV file, here in the repo, so every PC checks the same list online.
- **Real version checks:** newest release from the GitHub Releases API, compared by SemVer
  (`3.0.0-alpha15 < 3.0.0-beta1 < 3.0.0-rc1 < 3.0.0`).
- **Verified downloads:** SHA256 from GitHub is checked when the release provides it.
- **Side by side:** every version gets its own folder, a junction always points to the current one.
- **Two source types, one table:** portable apps from GitHub releases and local
  git working copies (`GitFolders`) are checked and updated together. The status
  check starts with `Prüfe X Apps und Y GitHub-Repos ...` so you see what is being checked.
- **Config included:** menu `[2] Apps` installs, starts programs through the
  junction and finds `.env` configs to edit in json-config-editor.

The menu and messages are in German. Colors follow a semantic scheme
(cyan navigation/hotkeys, yellow action needed, green current, red errors,
gray secondary); color only amplifies, the text always carries the meaning.
`NO_COLOR=1` or redirected output gives plain text.

The cursor menu and color code lives in the `RelaxedIT.ConsoleMenu` module
(josy1024/RelaxedIT, `src/RelaxedIT.ConsoleMenu`) and is embedded into
`Setup-Apps.ps1` between BEGIN/END markers, so the script stays one
dependency-free file. Do not edit that region by hand; change the module,
then run `tools/Sync-ConsoleMenu.ps1`. CI runs it with `-Check` and turns red when
the copy no longer matches the module. Nothing is loaded at runtime: setup-apps
neither needs nor uses an installed RelaxedIT module.

## Quick start

Easy installation line, see above. Alternatives: `git clone
https://github.com/josy1024/setup-apps.git` into `C:\Setup\app`, or download
`setup-apps-<version>.zip` from the [latest release](https://github.com/josy1024/setup-apps/releases/latest)
and unpack it to `C:\Setup\app\setup-apps`. Then start `Setup-Apps.cmd`.

On the **first start** the menu asks two things and saves them to `%APPDATA%\setup-apps\setup-apps.config.json`:

1. **Online app list:** `owner/repo`, a github.com link, a direct URL to a CSV, or `lokal`.
   Enter keeps the default `josy1024/setup-apps` (this repo's `apps.csv`).
2. **Target folder for the apps:** default is the parent of the repo folder (e.g. `C:\Setup\app`).

Change it later with menu `[3] > [4]` or `-Configure`.

## Folder layout

```
C:\Setup\app\
├─ setup-apps\                 the program (script, apps.csv, README)
├─ setup-apps-Cache\           list and API cache, downloads, staging, logs
├─ FreeCAD-26.3\               one folder per version
├─ FreeCAD  ->  FreeCAD-26.3   junction to the current version
└─ ...
%APPDATA%\setup-apps\
├─ setup-apps.config.json      your settings
├─ apps.local.csv              optional: your own extra apps, override by name
└─ apps.state.json             what setup-apps installed (versions, history)
Start menu: Programs\Portable Apps\FreeCAD.lnk  (points through the junction)
            Programs\Portable Apps\Setup-Apps Script.lnk  (opens this script's menu)
```

## Folders

Program, settings and cache are kept separate, never mixed:

| What | Where |
|---|---|
| Program | `C:\Setup\app\setup-apps` (package files only) |
| Settings | `%APPDATA%\setup-apps` (`setup-apps.config.json`, `apps.local.csv`, `apps.state.json`); if a config exists in `C:\Setup\app\setup-apps-Config` that shared folder is used by accounts without their own config (create it by hand). Override with `SETUP_APPS_CONFIG_DIR`. |
| Cache/temp | `C:\Setup\app\setup-apps-Cache` (list cache, downloads, self-update staging) |
| Apps | `C:\Setup\app\<App>-<version>` plus junction |

Old settings in the program or app folder are copied to the settings folder
once, never deleted.

## Menu

Max 7 entries per level, status table always on top:

```
  [1] Updates + fehlende installieren (n)   install missing and outdated apps
  [2] Apps >                                install, start a program,
                                            edit a .env config (suggestions)
  [3] Software & Listen >                   add software by GitHub link,
                                            custom web lists, apps.local.csv,
                                            online list / setup,
                                            [5] git folders (add / adopt)
  [4] Status neu prüfen                     query versions again
  [5] Einstellungen >                       DryRun, Start menu shortcuts,
                                            versions to keep, target folder,
                                            [5] edit a .env config
  [6] Wartung >                             prune old versions, self-update,
                                            open target folder
  [q] Beenden
```

Submenus go back with `[z]` or Esc. Before the table, one line says what is
being checked: `Prüfe X Apps und Y GitHub-Repos ...` with the real numbers.
The `Liste` column shows where a row came from (`online`, `custom`, `lokal`,
`git` for a git working copy). Status per row: `fehlt` (missing), `Update`,
`aktuell` (current), `neuer` (installed is newer than the list's newest; left
alone by updates), `FEHLER` when a check could not run.

## Parameters

| Parameter | Meaning |
|---|---|
| *(none)* | Interactive menu (first start: setup questions) |
| `-List` | Show status, change nothing |
| `-Update` | Install missing and outdated apps |
| `-Update -InstalledOnly` | Only update apps that are already installed |
| `-InstallTask` / `-RemoveTask` | Daily automatic update as your user on / off |
| `-Log` | Also write the output to `setup-apps-Cache\logs\update-<month>.log` (kept 90 days) |
| `-Install A,B` | Install these apps (also forces a downgrade if chosen) |
| `-All` | Install all apps |
| `-DryRun` | Only show what would happen |
| `-Prune [-Keep 2]` | Delete old versions installed by setup-apps, keep N per app |
| `-NoShortcut` | No Start menu shortcuts (also no Setup-Apps Script entry) |
| `-Repo owner/repo [-Branch main]` | Use `apps.csv` from another GitHub repo |
| `-ListUrl <url>` | Use a CSV from any URL (github.com links are converted to raw) |
| `-LocalOnly` | No online list: repo `apps.csv` + `apps.local.csv` only (custom lists from cache) |
| `-Add <github-link>` | Add software by pasting a GitHub link, pick the portable asset, entry goes to `apps.local.csv` |
| `-AddList <link>` | Add a custom app list by weblink (CSV URL, `owner/repo` or github.com link), stored in the config |
| `-AddGit <repo> -GitPath <path> [-GitBranch main] [-GitName name]` | Add a local git working copy (`GitFolders` in the config, menu `[3] > [5]`). Paths are stored in `$env:` form (e.g. `$env:APPDATA\PrusaSlicer3-dev\lua`) and resolved at runtime. Updated with menu `[1]`, `-Update` and the daily task: clone if missing, else `fetch` + `pull --ff-only`. Local changes or a diverged branch are warned about and skipped, never reset or forced |
| `-GitPath <path>` (alone) | Adopt an existing git working copy: repo (origin) and branch are read from the folder, nothing in it is changed. Menu `[3] > [5] > [u]` also proposes git folders found under the app folder and `%APPDATA%`. No remote or detached HEAD: clear message, enter it manually with `-AddGit` |
| `-Config [<path>]` | Edit a `.env` in json-config-editor: path to the `.env`, to `.example.env`/`.env.example`, or to the folder containing one. Missing `.env` is copied from the example file, never overwritten. Without a path it searches the program folders (current version via junction, no old versions), your git folders, `%APPDATA%\<program>` and `setup-apps-Config` (max. 3 levels deep, no cache, no `.git`) and suggests what it finds with its state (`.env` present / example only / both); non-interactive it just lists the finds. No list fetch, works offline. Menu `[2] > [4]` or `[5] > [5]` |
| `-ConfigDir <folder>` | With `-Config`: folder where the real `.env` lives or is created, when the example file is elsewhere (example in the repo, `.env` in your config). `$env:VAR`, `${VAR}` and `%VAR%` are expanded in both parameters |
| `-AppDir <path>` | Target folder for this run |
| `-Configure` | Run the setup questions again |
| `-Check` | Optimization check: program files present, junctions and Start menu shortcuts point to the current version; prompts before repairing (elevated: junctions auto, no shortcuts). Also runs on menu start and after installs/updates, and as Wartung `[4]` |
| `-SelfUpdate` | Update setup-apps itself: it is a row in `apps.csv`, the package ZIP is staged (SHA-checked), applied by a detached updater after process exit, then restart; config and `apps.local.csv` preserved; in a git checkout `git pull` |
| `-Help` | Colored CLI help |
| `-AllowElevated` | Allow running elevated (alias `-AllowAdmin`). Elevated runs create no Start menu shortcuts, they would land in the elevated account's profile. SYSTEM is refused either way |

Parameters win over `setup-apps.config.json`, which wins over the defaults.

Exit codes for tasks: `0` = done or nothing to do, `1` = refused (SYSTEM, or elevated
without `-AllowElevated`), aborted, or `-Config` could not open the editor
(example and `.env` both missing, editor missing or older than 0.6.0), `2` = at least one app could not be checked or installed,
an unknown name after `-Install`, or `-SelfUpdate` failed.

```powershell
.\Setup-Apps.ps1 -List
.\Setup-Apps.ps1 -Update
.\Setup-Apps.ps1 -Install FreeCAD,OpenSCAD -DryRun
.\Setup-Apps.ps1 -Repo someone/their-apps -List
.\Setup-Apps.ps1 -ListUrl https://example.org/my-apps.csv -List
.\Setup-Apps.ps1 -Add https://github.com/owner/repo
.\Setup-Apps.ps1 -AddList https://example.org/team-apps.csv
.\Setup-Apps.ps1 -AddGit josy1024/prusaslicer-lua -GitPath "$env:APPDATA\PrusaSlicer3-dev\lua"
.\Setup-Apps.ps1 -Config
.\Setup-Apps.ps1 -Config C:\Tools\my-script\.env
.\Setup-Apps.ps1 -Config "$env:APPDATA\PrusaSlicer3-dev\lua\tools\.env.example" -ConfigDir "$env:APPDATA\prusaslicer-lua"
```

Start a program: menu `[2] Apps > [3]` lists the installed apps and starts
the exe through the junction, so always the current version. A missing exe is
reported plainly instead of failing.

Edit a script config: menu `[2] Apps > [4]` (or `[5] > [5]`, or `-Config`
without a path) searches for `.env`, `.example.env` and `.env.example` in the
program folders (current version via junction only), your git folders,
`%APPDATA%\<program>` and `setup-apps-Config`, at most 3 levels deep and
skipping cache and `.git`, then suggests the finds with their state. Picking
one, or giving `-Config <path>`, starts the installed
[json-config-editor](https://github.com/josy1024/json-config-editor) (a row in
`apps.csv`, needs the .NET 10 Desktop Runtime) on the `.env`. If the `.env` is
missing it is first copied from `.example.env`/`.env.example` — into the same
folder, or into `-ConfigDir` when the example lives in the repo and the real
config belongs elsewhere. An existing `.env` is never overwritten. The editor
gets `--base <example> --user <.env>` when an example file is known, so defaults
and descriptions come from the example and only the `.env` is written. If the
editor is missing or older than 0.6.0 (no `.env` support yet), `-Config` says so
and names `-Install json-config-editor` as the next step; in the menu it asks
whether to install it now. `-DryRun` only shows the copy and the start.

Unattended: switch on menu `[6] > [5]`, or once as your normal user:

```powershell
.\Setup-Apps.ps1 -InstallTask
```

That creates a daily task (12:00, missed runs are caught up) that runs as you, without
admin rights: `-Update -InstalledOnly -Log`. It only updates what is installed, shares your
settings with the menu and logs to `setup-apps-Cache\logs`. The menu shows the last result.

setup-apps refuses to run as SYSTEM, so do not put it into a system updater task such as
RelaxedIT.Update.Task: you can edit this script, and a SYSTEM task running it would give
every program you start a way to become SYSTEM.

## Where the app list comes from

1. **Custom web lists first:** lists added via menu `[3] > [2]` or `-AddList` are refreshed
   before everything else on every run and cached robustly in `setup-apps-Cache\lists`
   (atomic write, last good copy). If a fetch fails or returns nothing valid, the
   cached copy is used and shown as such; broken rows are skipped and a good cache
   is never overwritten by an empty one. A corrupt cache is discarded and rebuilt.
2. **Online list:** `-ListUrl`/`-Repo`, else the config file, else this repo's `apps.csv`.
3. **Fallback** if offline: `apps.csv` next to the script.
4. **Merge order:** online list, then custom web lists, then
   `apps.local.csv` on top; same `Name` overrides.

Lines whose `Name` starts with `#` are ignored.

## CSV format

```csv
Name,Type,Source,AssetPattern,Channel,TagFilter,Exe,Description
PrusaSlicer,github,prusa3d/PrusaSlicer,\.zip$,pre,^version_3\.,PrusaSlicer.exe,PrusaSlicer 3.x
```

| Column | Meaning |
|---|---|
| `Name` | Display name and folder prefix (`Name-Version`), junction and shortcut name |
| `Type` | `github` (releases API) or `url` (fixed download URL, version taken from the file name) |
| `Source` | `owner/repo`, or the download URL for `url` |
| `AssetPattern` | Regex for the release file, e.g. `win-x64\.zip$` |
| `Channel` | `stable` = no pre-releases, `pre` = newest including alpha/beta/RC |
| `TagFilter` | Optional regex on the release tag, e.g. `^version_3\.` to stay on 3.x |
| `Exe` | Program file for the shortcut; searched in subfolders if not found directly |
| `Description` | Free text |

Supported downloads: `.zip`, `.7z`, `.tar.*` (unpacked with Windows' built-in `tar`), or a single file such as a portable `.exe`.
Installers (`setup.exe`, `.msi`) are not run on purpose: setup-apps stays portable and admin-free.

### Adding an app

1. Open the project's GitHub releases page and look at the file names of the Windows download.
2. Write a regex that matches only that file (`AssetPattern`).
3. Add a line to `apps.csv` (for everyone) or `apps.local.csv` (only this PC).
4. Check with `-List`, then `-Install <Name> -DryRun`.

## How the version check works

1. `GET https://api.github.com/repos/<owner>/<repo>/releases` (newest first). Drafts are skipped,
   pre-releases too on channel `stable`, `TagFilter` is applied. The first release with a file
   matching `AssetPattern` wins.
2. The version is the tag from its first digit on: `version_3.0.0-beta1` → `3.0.0-beta1`, `v0.5.1` → `0.5.1`.
3. The installed version comes from `apps.state.json`; for apps installed by hand it is read
   from folder names like `Name-1.2.3` or `Name_1.2.3` (highest wins).
4. Compared with `Compare-Version` (SemVer rules, tolerant):
   numbers numerically (`2.9.8 < 2.9.10`, `26.3 = 26.3.0`), a release beats its pre-releases,
   `beta9 < beta10`, case-insensitive, build metadata after `+` ignored.

The GitHub API allows 60 requests per hour without login. For many apps set a token:
`$env:GITHUB_TOKEN = '<token>'` (no scopes needed for public repos).

GitHub API answers are cached in `setup-apps-Cache\api` with ETag
revalidation (a 304 costs no rate limit), 15 minutes fresh, and the last
good copy is used when the API is unreachable or rate-limited. Set
`GITHUB_TOKEN` to raise the limit from 60 to 5000 requests/hour. Downloads
are SHA256-checked against the release asset digest whenever GitHub
provides one.
Installs are transactional: the package is extracted to staging under
`setup-apps-Cache` first and only then swapped into the version folder
(an existing partial folder is renamed aside and replaced); install
state is written last, after junction and shortcut. Config and state
files carry `"schema": 1`; files without it are read as schema 1, a
newer schema is warned about and never overwritten blindly.
Self-update checks write access first, retries locked files for about
10 seconds per file and restores the old files if something fails. The
downloaded package is kept, the reason goes to
`setup-apps-Cache\self-update.log`, and the next start shows it, also when
the updater could not start at all (e.g. scripts blocked by policy).
If the same update is applied twice, the updaters take turns and the later
one only notes in the log that the version is already installed.

## Robustness and self-healing

What is already built in, so a bad day stays a message instead of a broken install:

- **Last-good caches:** custom lists and GitHub API answers are cached
  atomically; a failed fetch, an empty list or a rate limit falls back to the
  last good copy, a corrupt cache is discarded and rebuilt.
- **Transactional installs:** download, SHA256 check and extraction happen in
  staging first, then the version folder is swapped in and the state written
  last. A failed install leaves the previous version, junction and state alone.
- **Config that heals:** config/state carry `"schema": 1`, a newer schema is
  never overwritten blindly, and git-folder entries truncated by an old
  JSON-depth bug are repaired back into objects on load instead of vanishing.
  Both files are written atomically with a `.bak` of the last good version
  beside them; an unreadable file is restored from that backup and the broken
  copy kept as `.corrupt-<date>`, never deleted.
- **One changing run at a time:** installs, updates, git pulls and prune take
  a run lock in the cache (PID, start time, mode). A second changing run waits
  briefly, then says clearly who is running instead of installing twice;
  status-only runs (`-List`, `-Help`, `-Check`) and `-DryRun` stay free. A
  stale lock from a dead process is taken over with a message.
- **Housekeeping:** leftovers of crashed runs older than 24h (install staging,
  `.old-<id>` folders, temp files, partial downloads) are cleaned up at start,
  only setup-apps' own patterns in its own folders. The optimization check
  also catches state pointing at a deleted folder or a version that does not
  match the folder name, and repairs state, junction and shortcut together.
- **Links repaired:** the optimization check (menu start, after installs,
  `-Check`) verifies program file, junction and Start menu shortcut and
  repairs them after asking; elevated runs repair junctions only.
- **Self-update with a way back:** staged, SHA-checked, applied by a detached
  updater under a lock, old files backed up and restored on failure, the
  reason kept in `setup-apps-Cache\self-update.log` and shown at next start.
- **Git folders are read-only until safe:** status uses `ls-remote` without
  touching the working copy; updates are `pull --ff-only`, dirty or diverged
  folders are skipped with a warning, never reset, forced or stashed.
- **Tests that start the script:** besides unit tests, CI checks every script
  parameter against internal variables (AST) and really starts
  `Setup-Apps.ps1` with an existing config, in PowerShell 7 and 5.1. Every
  function in the script (including the embedded ConsoleMenu) is called by at
  least one Pester test; a coverage guard fails CI when a new function has no
  test. Network is mocked or served from cache fixtures, never real GitHub.

## Architecture

![setup-apps architecture](docs/architecture.svg)

One PowerShell script, layered inside: entry points (cursor menu with the
Apps hub, CLI, daily task) over presentation (embedded RelaxedIT.ConsoleMenu,
hash-checked in CI, nothing loaded at runtime), two source types (apps from
CSV lists, git folders from the local config) and a core of status check,
install/update engine, `.env` config search, optimization check and staged
self-update. Program, settings, cache and apps/git folders live in separate
folders and are never mixed.

## Tests

```powershell
Invoke-Pester .\tests
```

Needs [Pester 5](https://pester.dev) (`Install-Module Pester -Scope CurrentUser`).

CI ([.github/workflows/test.yml](.github/workflows/test.yml)) runs the same tests on
GitHub on every push to `main` and every pull request: parse check plus Pester on
`windows-latest`, once with PowerShell 7 (`pwsh`) and once with Windows PowerShell 5.1,
plus a job that fails when the embedded ConsoleMenu copy no longer matches the
RelaxedIT module. Test files cover version comparison, the embedded menu,
`.env` search, git-folder config save/load and repair, parameter robustness
(AST: no parameter may collide with an internal variable), a real script
start with an existing config, and general robustness cases.

## Requirements

- Windows 10/11, PowerShell 7 (`pwsh`) or Windows PowerShell 5.1
- `tar.exe` and `curl.exe` (built into Windows 10 1803+)
- `git` only for git folders, cloning, or self-update inside a checkout; the package ZIP needs no git

## License

[MIT](LICENSE). The apps installed by setup-apps keep their own licenses.
