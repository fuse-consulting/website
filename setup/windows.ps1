# Fuse website: one-step setup for Windows 10 and 11.
#   irm https://raw.githubusercontent.com/fuse-consulting/website/main/setup/windows.ps1 | iex
# Installs Git and GitHub's official "gh" tool in the person's own account, signs in to
# GitHub, downloads the website folder and opens it in the Claude app. No administrator
# password. Safe to run again: it only does what is missing. Plain ASCII on purpose.
# $env:FUSE_FROM_CLAUDE = '1': run by Claude, without a PowerShell window.

function Install-FuseWebsite {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $repo   = 'fuse-consulting/website'
    $dir    = if ($env:FUSE_DIR) { $env:FUSE_DIR } else { Join-Path $env:USERPROFILE 'fuse-website' }
    $progs  = Join-Path $env:LOCALAPPDATA 'Programs'
    $ghDir  = Join-Path $progs 'GitHubCLI'
    $prompt = 'Check that my setup works: follow .claude/skills/check-setup/SKILL.md, then tell me how to write my first request.'
    $script:etape = 0
    $installed = $false

    function Step($n, $t) { $script:etape = $n; Write-Host ''; Write-Host "[$n/6] $t" -ForegroundColor White }
    function Ok($t)  { Write-Host '   OK  ' -ForegroundColor Green -NoNewline; Write-Host $t }
    function Say($t) { Write-Host "   $t" }
    function Update-FusePath {
        $env:Path = (@([Environment]::GetEnvironmentVariable('Path', 'Machine'), [Environment]::GetEnvironmentVariable('Path', 'User'),
            (Join-Path $progs 'Git\cmd'), (Join-Path $env:ProgramFiles 'Git\cmd'), (Join-Path $ghDir 'bin')) | Where-Object { $_ }) -join ';'
    }
    function Add-FuseUserPath($p) {
        $u = [Environment]::GetEnvironmentVariable('Path', 'User')
        if (-not $u) { $u = '' }
        if (($u -split ';') -notcontains $p) { [Environment]::SetEnvironmentVariable('Path', (($u.TrimEnd(';') + ';' + $p).TrimStart(';')), 'User') }
    }
    # A native command: its text, or $null when it fails (Windows PowerShell 5.1 turns stderr into errors)
    function Run($exe, [string[]]$a) {
        $ErrorActionPreference = 'Continue'
        $r = & $exe @a 2>$null
        if ($LASTEXITCODE -ne 0) { return $null }
        return (($r | Out-String).Trim())
    }
    function Has($name) { return [bool](Get-Command $name -CommandType Application -ErrorAction SilentlyContinue) }

    try {
        Write-Host ''
        Write-Host 'Fuse website setup. It takes a few minutes; the live website does not change.'
        $arm = ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') -or ($env:PROCESSOR_ARCHITEW6432 -eq 'ARM64')
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ('fuse-' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $tmp | Out-Null

        # 1. Git
        Step 1 'Git'
        if (-not $env:FUSE_FORCE_INSTALL) { Update-FusePath }
        if ($env:FUSE_FORCE_INSTALL -or -not (Has 'git.exe')) {
            Say 'Downloading Git, about 70 MB.'
            $rel = Invoke-RestMethod -UseBasicParsing 'https://api.github.com/repos/git-for-windows/git/releases/latest'
            $re  = if ($arm) { '^Git-[\d.]+-arm64\.exe$' } else { '^Git-[\d.]+-64-bit\.exe$' }
            $as  = $rel.assets | Where-Object { $_.name -match $re } | Select-Object -First 1
            if (-not $as) { throw 'the Git installer was not found' }
            $exe = Join-Path $tmp $as.name
            Invoke-WebRequest -UseBasicParsing $as.browser_download_url -OutFile $exe
            $sum = 'sha256:' + (Get-FileHash $exe -Algorithm SHA256).Hash.ToLower()
            if ($as.digest -and ($as.digest -ne $sum)) { throw 'the downloaded Git file is not the one that was published' }
            $sig = Get-AuthenticodeSignature $exe
            if ($sig.Status -ne 'Valid') { throw "the Git installer is not signed correctly ($($sig.Status))" }
            Say 'Installing Git.'
            $p = Start-Process $exe -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/NOCANCEL', '/SP-', '/CURRENTUSER' -Wait -PassThru
            if ($p.ExitCode -ne 0) { throw "the Git installer stopped (code $($p.ExitCode))" }
            $installed = $true
            Update-FusePath
        }
        $v = Run 'git' @('--version'); if (-not $v) { throw 'Git does not start' }
        Ok $v

        # 2. gh, GitHub's official tool
        Step 2 'GitHub tool'
        if ($env:FUSE_FORCE_INSTALL -or -not (Has 'gh.exe')) {
            $rel  = Invoke-RestMethod -UseBasicParsing 'https://api.github.com/repos/cli/cli/releases/latest'
            $ver  = $rel.tag_name.TrimStart('v')
            $name = 'gh_{0}_windows_{1}.zip' -f $ver, $(if ($arm) { 'arm64' } else { 'amd64' })
            $base = "https://github.com/cli/cli/releases/download/$($rel.tag_name)"
            $zip  = Join-Path $tmp $name
            Invoke-WebRequest -UseBasicParsing "$base/$name" -OutFile $zip
            $list = Join-Path $tmp 'sums.txt'
            Invoke-WebRequest -UseBasicParsing "$base/gh_${ver}_checksums.txt" -OutFile $list
            $line = Get-Content $list | Where-Object { $_ -match ('\s' + [Regex]::Escape($name) + '$') } | Select-Object -First 1
            if (-not $line -or (($line -split '\s+')[0] -ne (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower())) { throw 'the downloaded GitHub tool is not the one that was published' }
            $out = Join-Path $tmp 'gh'
            Expand-Archive $zip -DestinationPath $out -Force
            $found = Get-ChildItem $out -Recurse -Filter 'gh.exe' | Select-Object -First 1
            if (-not $found) { throw 'the GitHub tool could not be unpacked' }
            New-Item -ItemType Directory -Force -Path (Join-Path $ghDir 'bin') | Out-Null
            Copy-Item $found.FullName (Join-Path $ghDir 'bin\gh.exe') -Force
            Add-FuseUserPath (Join-Path $ghDir 'bin')
            $installed = $true
            Update-FusePath
        }
        $v = Run 'gh' @('--version'); if (-not $v) { throw 'the GitHub tool does not start' }
        Ok (($v -split "`n")[0].Trim())
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue

        # 3. The person's GitHub account
        Step 3 'Your GitHub account'
        if ($null -eq (Run 'gh' @('auth', 'status', '--hostname', 'github.com'))) {
            if ($env:FUSE_FROM_CLAUDE) {
                Say 'Open the address below, sign in to GitHub, type the code, click Authorize.'
                Start-Process 'https://github.com/login/device'
            } else {
                Say 'A code is copied for you. Press Enter, sign in to GitHub in the browser, paste the code, click Authorize.'
            }
            Say 'No GitHub account yet? Create one on that same page, it is free.'
            $ErrorActionPreference = 'Continue'
            if ($env:FUSE_FROM_CLAUDE) { $null | & gh auth login --hostname github.com --git-protocol https --web 2>&1 | ForEach-Object { Write-Host "$_" } }
            else { & gh auth login --hostname github.com --git-protocol https --web --clipboard }
            $code = $LASTEXITCODE
            $ErrorActionPreference = 'Stop'
            if ($code -ne 0) { throw 'the GitHub sign-in did not finish' }
        }
        if ($null -eq (Run 'gh' @('auth', 'setup-git', '--hostname', 'github.com'))) { throw 'Git could not be connected to GitHub' }
        $login = if ($env:FUSE_LOGIN) { $env:FUSE_LOGIN } else { Run 'gh' @('api', 'user', '--jq', '.login') }
        $id    = if ($env:FUSE_ID) { $env:FUSE_ID } else { Run 'gh' @('api', 'user', '--jq', '.id') }
        if (-not $login) { throw 'GitHub does not say which account is signed in' }
        Ok "Signed in as $login"

        # 4. The right to edit the website
        Step 4 'Your access to the website'
        $n = 0
        # FUSE_SKIP_ACCESS: automatic tests only, their account cannot be invited
        while (-not $env:FUSE_SKIP_ACCESS -and (Run 'gh' @('api', "repos/$repo", '--jq', '.permissions.push')) -ne 'true') {
            $inv = $null
            $all = Run 'gh' @('api', 'user/repository_invitations')
            if ($all) { $inv = ($all | ConvertFrom-Json) | Where-Object { $_.repository.full_name -eq $repo } | Select-Object -First 1 }
            if ($inv) {
                Say "Marc-Antoine's invitation is here, accepting it."
                Run 'gh' @('api', '-X', 'PATCH', "user/repository_invitations/$($inv.id)") | Out-Null
            } elseif ($n -eq 0) {
                Say "Tell Marc-Antoine your GitHub name:  $login"
                Say 'He invites you, and this window continues by itself.'
            }
            Start-Sleep 6; $n++
            if ($n -gt 600) { throw "account $login is not invited to $repo yet" }
        }
        Ok "$login can edit the website"

        # 5. The website folder (in the user folder, never in Documents: OneDrive would sync it)
        Step 5 'The website folder'
        if (Test-Path (Join-Path $dir '.git')) {
            if ((Run 'git' @('-C', $dir, 'remote', 'get-url', 'origin')) -notmatch [Regex]::Escape($repo)) { throw "$dir already exists and is another project" }
            if ($null -eq (Run 'git' @('-C', $dir, 'fetch', '--quiet', 'origin'))) { throw 'the latest version could not be downloaded' }
            if (-not (Run 'git' @('-C', $dir, 'status', '--porcelain')) -and (Run 'git' @('-C', $dir, 'branch', '--show-current')) -eq 'main') {
                if ($null -eq (Run 'git' @('-C', $dir, 'merge', '--quiet', '--ff-only', 'origin/main'))) { throw 'the folder could not be updated' }
            }
        } else {
            if (Test-Path $dir) { throw "$dir already exists and is not the website" }
            if ($null -eq (Run 'git' @('clone', '--quiet', "https://github.com/$repo.git", $dir))) { throw 'the website could not be downloaded' }
        }
        $mail = if ($id) { "$id+$login@users.noreply.github.com" } else { "$login@users.noreply.github.com" }
        Run 'git' @('-C', $dir, 'config', 'user.name', $login) | Out-Null
        Run 'git' @('-C', $dir, 'config', 'user.email', $mail) | Out-Null
        if ($null -eq (Run 'git' @('-C', $dir, 'push', '--quiet', '--dry-run', 'origin', 'HEAD:refs/heads/request/setup-dry-run'))) { throw 'GitHub refuses changes from this computer' }
        Ok $dir

        # 6. Claude
        Step 6 'Claude'
        $link = 'claude://code/new?folder=' + [Uri]::EscapeDataString($dir) + '&q=' + [Uri]::EscapeDataString($prompt)
        if ($env:FUSE_NO_APP) { Write-Host $link; Ok 'Ready'; return }
        $hasApp = { [bool](Get-AppxPackage -Name 'Claude' -ErrorAction SilentlyContinue) -or (Test-Path (Join-Path $env:LOCALAPPDATA 'AnthropicClaude\claude.exe')) -or (Test-Path 'HKCU:\Software\Classes\claude') }
        if (-not (& $hasApp)) {
            Say 'The download page opens: install Claude, open it and sign in with your Fuse account.'
            Start-Process 'https://claude.com/download'
            $n = 0
            while (-not (& $hasApp)) { Start-Sleep 5; $n++; if ($n -gt 360) { throw 'the Claude app is not installed' } }
            Read-Host '   When you are signed in to Claude, press Enter here' | Out-Null
        }
        if ($installed -and -not $env:FUSE_FROM_CLAUDE -and (Get-Process -Name 'claude' -ErrorAction SilentlyContinue)) {
            Say 'Claude must restart to find the new tools: near the clock, right-click the Claude icon, then Quit.'
            Read-Host '   When Claude is closed, press Enter here' | Out-Null
        }
        Start-Process $link
        Ok 'Claude is open on the website folder'
        Write-Host ''
        Write-Host 'Last step: in Claude, press Enter to send the message already written.' -ForegroundColor White
        Write-Host 'If Claude asks whether you trust the folder, say yes. You can close this window.'
        Write-Host ''
    } catch {
        Write-Host ''
        Write-Host "Stopped: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host 'Nothing is broken. Run the same line again, or send this text to Marc-Antoine:'
        Write-Host "   Windows setup, step $($script:etape): $($_.Exception.Message) (Windows $([Environment]::OSVersion.Version), $env:PROCESSOR_ARCHITECTURE)"
        Write-Host ''
        if ($env:FUSE_NO_APP) { throw }
    }
}
Install-FuseWebsite
