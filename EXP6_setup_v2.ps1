# CSC 6410 - Experiment 6: Docker container networking setup (revised)
# Run from Windows PowerShell with Docker Desktop running (NOT inside csc6410-lab).
# The first attempt stopped because this Docker engine rejects one-letter container names.
# Use longer Docker container names while keeping 'a' and 'b' as DNS aliases on exp6net.
# Review/adapt the comments to explain your own work before submitting this script.
# Safety: never removes existing containers/networks; never overwrites unrelated resources.

$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot

function Assert-DockerSuccess {
    param([string]$Action)
    if ($LASTEXITCODE -ne 0) {
        throw "Docker failed during $Action (exit code $LASTEXITCODE). Preserve the error output."
    }
}

# Check for conflicting container names before changing anything.
$existingNames = @(docker ps -a --format '{{.Names}}')
Assert-DockerSuccess 'container listing'
foreach ($containerName in @('exp6-a', 'exp6-b', 'exp6-c', 'web')) {
    if ($existingNames -contains $containerName) {
        throw "Container '$containerName' already exists; inspect it before rerunning the setup."
    }
}

# The first attempt may already have created exp6net. Reuse it ONLY if its
# driver and subnet match the planned isolated experiment network.
$networkNames = @(docker network ls --format '{{.Name}}')
Assert-DockerSuccess 'network listing'
if ($networkNames -contains 'exp6net') {
    Write-Host 'Found exp6net; verifying its configuration before reusing it...' -ForegroundColor Cyan
    $networkJson = @(docker network inspect exp6net)
    Assert-DockerSuccess 'inspecting existing exp6net'
    $networkInfo = ($networkJson -join "`n") | ConvertFrom-Json
    if ($networkInfo -is [array]) { $networkInfo = $networkInfo[0] }
    $subnet = $networkInfo.IPAM.Config[0].Subnet
    if ($networkInfo.Driver -ne 'bridge' -or $subnet -ne '10.66.6.0/24') {
        throw "exp6net is not the expected bridge network (driver=$($networkInfo.Driver), subnet=$subnet). Stop for review."
    }
    $attachedCount = @($networkInfo.Containers.PSObject.Properties).Count
    if ($attachedCount -ne 0) {
        throw "exp6net already has $attachedCount attached container(s). Stop and inspect before rerunning."
    }
    Write-Host 'Verified: exp6net is the correct, unused bridge (10.66.6.0/24).' -ForegroundColor Green
} else {
    Write-Host 'Creating exp6net (10.66.6.0/24)...' -ForegroundColor Cyan
    docker network create --driver bridge --subnet 10.66.6.0/24 exp6net
    Assert-DockerSuccess 'creating exp6net'
}

# Docker container names must be at least two characters in the installed engine.
# The network aliases 'a' and 'b' keep the assignment's DNS tests ('ping b') intact.
Write-Host 'Starting experiment containers a and b on exp6net...' -ForegroundColor Cyan
docker run -d --name exp6-a --hostname a --network exp6net --network-alias a alpine:3.20 sleep 360000
Assert-DockerSuccess 'starting exp6-a'
docker run -d --name exp6-b --hostname b --network exp6net --network-alias b alpine:3.20 sleep 360000
Assert-DockerSuccess 'starting exp6-b'

# This third container is intentionally on Docker's DEFAULT bridge, not exp6net.
Write-Host 'Starting experiment container c on the default bridge...' -ForegroundColor Cyan
docker run -d --name exp6-c --hostname c --network bridge alpine:3.20 sleep 360000
Assert-DockerSuccess 'starting exp6-c'

# Publish the web service locally on the Windows host: 127.0.0.1:8080 -> web:80.
Write-Host 'Starting nginx web service on exp6net...' -ForegroundColor Cyan
docker run -d --name web --network exp6net -p 127.0.0.1:8080:80 nginx:1.27-alpine
Assert-DockerSuccess 'starting web'

# Preserve actual names, allocated IPs and gateway for the report appendix.
Write-Host 'Saving experiment evidence...' -ForegroundColor Cyan
docker network inspect exp6net | Out-File -FilePath (Join-Path $PSScriptRoot 'EXP6_network_inspect.json') -Encoding utf8
Assert-DockerSuccess 'saving network inspect'
docker ps -a | Tee-Object -FilePath (Join-Path $PSScriptRoot 'EXP6_container_status.txt')
Assert-DockerSuccess 'saving container status'

Write-Host 'EXP6 SETUP COMPLETED. Share the output and network inspection before further tests.' -ForegroundColor Green
