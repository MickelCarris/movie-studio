# Push this project to a PRIVATE GitHub repository named movie-studio.
#
# Usage (PowerShell, from anywhere):
#   powershell -ExecutionPolicy Bypass -File D:\movie_studio\scripts\push_to_github.ps1
#
# First time: it asks you to log in to GitHub in the browser (a one-time code).
# It refuses to push if any secret, media or build file is tracked by git.
#
# Note: Windows PowerShell 5.1 turns a program's stderr output into a
# stopping error when $ErrorActionPreference is 'Stop' and stderr is
# redirected. gh and git write normal messages to stderr ("You are not logged
# in", push progress), so this script does NOT use 'Stop'; it checks every
# program's exit code ($LASTEXITCODE) itself instead.

$ErrorActionPreference = 'Continue'
$gh = 'D:\Tools\GitHubCLI\gh.exe'
$repoName = 'movie-studio'
Set-Location (Split-Path -Parent $PSScriptRoot)

function Stop-WithError([string]$message) {
    Write-Host $message -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $gh)) { Stop-WithError "GitHub CLI not found at $gh" }

# 1. Safety check: nothing secret, no media, no build output in any commit.
$history = git log --all --name-only --pretty=format: 2>$null
if ($LASTEXITCODE -ne 0) { Stop-WithError 'This folder is not a git repository.' }
$bad = $history | Sort-Object -Unique | Where-Object {
    $_ -match '(^|/)\.env($|\.)|kaggle\.json|\.(mp4|mov|mkv|webm|avi|wmv|mp3|wav|m4a|flac|apk|aab|jks|keystore|pem|key|p12|zip)$|(^|/)(build|\.dart_tool|\.gradle|\.kotlin|__pycache__|temp|\.pub-cache)/|local\.properties|key\.properties'
}
if ($bad) {
    Write-Host 'Refusing to push. These files are in the git history:' -ForegroundColor Red
    $bad | ForEach-Object { Write-Host "  $_" }
    exit 1
}
# git grep exits 1 when nothing matches, which is the good case here.
$keyLike = git grep -I -n -E 'AIza[0-9A-Za-z_-]{30,}|ghp_[0-9A-Za-z]{30,}|sk-[A-Za-z0-9]{30,}' $(git rev-list --all) -- . 2>$null
if ($keyLike) { Stop-WithError 'Refusing to push: something that looks like an API key is in the history.' }
Write-Host "Safety check passed: $((git ls-files).Count) tracked files, no secrets, media or build output."

# 2. Log in if needed (one-time code in the browser).
& $gh auth status *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host ''
    Write-Host 'Not logged in to GitHub yet. Starting the login:' -ForegroundColor Yellow
    Write-Host '  1. Press Enter when asked, or copy the one-time code shown below.'
    Write-Host '  2. Open https://github.com/login/device, paste the code and approve.'
    Write-Host '  (The code expires after 15 minutes.)'
    Write-Host ''
    & $gh auth login --hostname github.com --git-protocol https --web
    & $gh auth status *> $null
    if ($LASTEXITCODE -ne 0) { Stop-WithError 'GitHub login did not finish. Run this script again to retry.' }
}
& $gh auth setup-git *> $null
if ($LASTEXITCODE -ne 0) { Stop-WithError 'Could not connect git to your GitHub login.' }

# 3. Create the private repo the first time, then push.
$owner = & $gh api user --jq .login 2>$null
if ($LASTEXITCODE -ne 0 -or -not $owner) { Stop-WithError 'Could not read your GitHub user name.' }
$owner = "$owner".Trim()

& $gh repo view "$owner/$repoName" *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Creating private repository $owner/$repoName ..."
    & $gh repo create $repoName --private --source . --remote origin --description 'AI Movie Studio (Flutter + FastAPI, free offline AI)'
    if ($LASTEXITCODE -ne 0) { Stop-WithError 'Could not create the repository.' }
} else {
    $remotes = git remote
    if ($remotes -notcontains 'origin') {
        git remote add origin "https://github.com/$owner/$repoName.git"
        if ($LASTEXITCODE -ne 0) { Stop-WithError 'Could not add the GitHub remote.' }
    }
}

$visibility = & $gh repo view "$owner/$repoName" --json visibility --jq .visibility *>&1 | Where-Object { $_ -notmatch '^\s*$' } | Select-Object -First 1
if ("$visibility".Trim() -ne 'PRIVATE') {
    Stop-WithError "The repository is '$("$visibility".Trim())', not PRIVATE. Not pushing."
}

$branch = "$(git branch --show-current)".Trim()
git push -u origin $branch
if ($LASTEXITCODE -ne 0) { Stop-WithError 'git push failed.' }
Write-Host ''
Write-Host "Pushed to https://github.com/$owner/$repoName (private)" -ForegroundColor Green
