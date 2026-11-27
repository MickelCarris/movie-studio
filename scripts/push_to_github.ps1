# Push this project to a PRIVATE GitHub repository named movie-studio.
#
# Usage (PowerShell, from anywhere):
#   powershell -ExecutionPolicy Bypass -File D:\movie_studio\scripts\push_to_github.ps1
#
# First time: it asks you to log in to GitHub in the browser (a one-time code).
# It refuses to push if any secret, media or build file is tracked by git.

$ErrorActionPreference = 'Stop'
$gh = 'D:\Tools\GitHubCLI\gh.exe'
$repoName = 'movie-studio'
Set-Location (Split-Path -Parent $PSScriptRoot)

if (-not (Test-Path $gh)) { throw "GitHub CLI not found at $gh" }

# 1. Safety check: nothing secret, no media, no build output in any commit.
$bad = git log --all --name-only --pretty=format: | Sort-Object -Unique | Where-Object {
    $_ -match '(^|/)\.env($|\.)|kaggle\.json|\.(mp4|mov|mkv|webm|avi|wmv|mp3|wav|m4a|flac|apk|aab|jks|keystore|pem|key|p12|zip)$|(^|/)(build|\.dart_tool|\.gradle|\.kotlin|__pycache__|temp|\.pub-cache)/|local\.properties|key\.properties'
}
if ($bad) {
    Write-Host 'Refusing to push. These files are in the git history:' -ForegroundColor Red
    $bad | ForEach-Object { Write-Host "  $_" }
    exit 1
}
$keyLike = git grep -I -n -E 'AIza[0-9A-Za-z_-]{30,}|ghp_[0-9A-Za-z]{30,}|sk-[A-Za-z0-9]{30,}' $(git rev-list --all) -- . 2>$null
if ($keyLike) {
    Write-Host 'Refusing to push: something that looks like an API key is in the history.' -ForegroundColor Red
    exit 1
}
Write-Host "Safety check passed: $((git ls-files).Count) tracked files, no secrets, media or build output."

# 2. Log in if needed (opens a one-time code flow in the browser).
& $gh auth status 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host 'Log in to GitHub: copy the code shown, then open https://github.com/login/device'
    & $gh auth login --hostname github.com --git-protocol https --web
    if ($LASTEXITCODE -ne 0) { throw 'GitHub login failed.' }
}
& $gh auth setup-git | Out-Null

# 3. Create the private repo the first time, then push.
$owner = (& $gh api user --jq .login).Trim()
& $gh repo view "$owner/$repoName" 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    & $gh repo create $repoName --private --source . --remote origin --description 'AI Movie Studio (Flutter + FastAPI, free offline AI)'
    if ($LASTEXITCODE -ne 0) { throw 'Could not create the repository.' }
} elseif (-not (git remote | Select-String -Quiet '^origin$')) {
    git remote add origin "https://github.com/$owner/$repoName.git"
}
$visibility = (& $gh repo view "$owner/$repoName" --json visibility --jq .visibility).Trim()
if ($visibility -ne 'PRIVATE') { throw "The repository is $visibility, not PRIVATE. Not pushing." }

$branch = (git branch --show-current).Trim()
git push -u origin $branch
if ($LASTEXITCODE -ne 0) { throw 'git push failed.' }
Write-Host "Pushed to https://github.com/$owner/$repoName (private)" -ForegroundColor Green
