param(
    [string]$Repository = 'Vexrina/shop-keeper',
    [string]$Tag = 'v0.1.0',
    [Parameter(Mandatory = $true)][string]$Asset
)

$ErrorActionPreference = 'Stop'
$assetPath = (Resolve-Path -LiteralPath $Asset).Path

# Use the same Git Credential Manager account as git push.
# Credentials remain in memory and are never printed or written to a file.
$gitProcess = New-Object System.Diagnostics.Process
$gitProcess.StartInfo.FileName = 'git'
$gitProcess.StartInfo.Arguments = 'credential fill'
$gitProcess.StartInfo.UseShellExecute = $false
$gitProcess.StartInfo.RedirectStandardInput = $true
$gitProcess.StartInfo.RedirectStandardOutput = $true
$gitProcess.StartInfo.RedirectStandardError = $true
$gitProcess.StartInfo.CreateNoWindow = $true
$gitProcess.StartInfo.EnvironmentVariables['GIT_TERMINAL_PROMPT'] = '0'
$gitProcess.StartInfo.EnvironmentVariables['GCM_INTERACTIVE'] = 'Never'
[void]$gitProcess.Start()
$gitProcess.StandardInput.Write("protocol=https`nhost=github.com`n`n")
$gitProcess.StandardInput.Close()
$credentialText = $gitProcess.StandardOutput.ReadToEnd()
$null = $gitProcess.StandardError.ReadToEnd()
$gitProcess.WaitForExit()
if ($gitProcess.ExitCode -ne 0) { throw 'GitHub credentials are unavailable in Git Credential Manager.' }
$credential = @{}
foreach ($line in $credentialText -split "`n") {
    $separator = $line.IndexOf('=')
    if ($separator -gt 0) { $credential[$line.Substring(0, $separator)] = $line.Substring($separator + 1).TrimEnd("`r") }
}
if (-not $credential['password']) { throw 'GitHub access token is unavailable.' }
$headers = @{
    Authorization = 'Bearer ' + $credential['password']
    Accept = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
}
$api = "https://api.github.com/repos/$Repository"
$release = Invoke-RestMethod -Uri "$api/releases/tags/$Tag" -Headers $headers
$assetName = [IO.Path]::GetFileName($assetPath)
if ($release.assets | Where-Object { $_.name -eq $assetName }) {
    throw "Asset $assetName already exists. Existing assets are not overwritten."
}
$uploadUrl = $release.upload_url -replace '\{.*\}$', ''
$uploaded = Invoke-RestMethod -Uri ($uploadUrl + '?name=' + [Uri]::EscapeDataString($assetName)) -Method Post -Headers $headers -ContentType 'application/zip' -InFile $assetPath
$notesPath = Join-Path (Split-Path $PSScriptRoot -Parent) '.github/RELEASE_NOTES.md'
$payload = @{ body = [IO.File]::ReadAllText($notesPath) } | ConvertTo-Json
$null = Invoke-RestMethod -Uri "$api/releases/$($release.id)" -Method Patch -Headers $headers -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($payload))
Write-Output "Release: $($release.html_url)"
Write-Output "Download: $($uploaded.browser_download_url)"
Write-Output "Bytes uploaded: $($uploaded.size)"
