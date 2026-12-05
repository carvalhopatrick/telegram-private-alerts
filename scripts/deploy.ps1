param(
    [string]$RemoteHost = "patrick@ppc-rpi",
    [string]$RemoteDir = "~/projects/telegram-private-alerts",
    [string]$Service = "telegram-alerts.service"
)

$ErrorActionPreference = "Stop"

Write-Host "1/3 Copying config.jsonc and .env to $RemoteHost..." -ForegroundColor Cyan
scp config.jsonc .env "${RemoteHost}:${RemoteDir}/"
if ($LASTEXITCODE -ne 0) { throw "scp failed with exit code $LASTEXITCODE" }

Write-Host "2/3 Pulling latest code and restarting $Service..." -ForegroundColor Cyan
ssh -t $RemoteHost "cd $RemoteDir && git pull && sudo systemctl restart $Service && sudo systemctl status $Service --no-pager -n 10"
if ($LASTEXITCODE -ne 0) { throw "ssh deploy failed with exit code $LASTEXITCODE" }

Write-Host "3/3 Deploy complete!" -ForegroundColor Green
