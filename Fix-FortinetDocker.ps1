# Fix-FortinetDocker.ps1
# Diagnoses and attempts to fix Docker networking after Forticlient VPN disconnect on Windows 11

param(
    [int[]]$TestPorts = @(8080),  # Specify one or more ports to check (e.g., @(5678,8080))
    [switch]$RestartDocker  # Use -RestartDocker to also restart Docker Desktop service
)

# Enhanced Diagnostic Tests
function Test-NetworkState {
    # 1. Network Adapter Check
    Write-Host "\n[Network Adapter Diagnosis]" -ForegroundColor Cyan
    $dockerAdapters = Get-NetAdapter | Where-Object {$_.Name -like "*Docker*" -or $_.Name -like "*WSL*"}
    if (-not $dockerAdapters) {
        Write-Host "WARNING: No Docker network adapters found" -ForegroundColor Red
    } else {
        $dockerAdapters | Format-Table Name, Status, InterfaceDescription -AutoSize
    }

    # 2. Route Analysis
    Write-Host "\n[Route Diagnosis]" -ForegroundColor Cyan
    $vpnRoutes = route print | Select-String "10." | Select-String "On-link" -NotMatch
    if ($vpnRoutes) {
        Write-Host "WARNING: Potential VPN routes still active:" -ForegroundColor Yellow
        $vpnRoutes
    } else {
        Write-Host "No lingering VPN routes detected" -ForegroundColor Green
    }

    # 3. DNS Configuration
    Write-Host "\n[DNS Diagnosis]" -ForegroundColor Cyan
    Get-DnsClientServerAddress -AddressFamily IPv4 | 
        Where-Object {$null -ne $_.ServerAddresses} | 
        Format-Table InterfaceAlias, ServerAddresses -AutoSize

    # 4. Firewall Check
    Write-Host "\n[Firewall Diagnosis]" -ForegroundColor Cyan
    foreach ($port in $TestPorts) {
        $rule = Get-NetFirewallRule | 
            Where-Object {$_.LocalPorts -eq $port -and $_.Enabled -eq "True"}
        if (-not $rule) {
            Write-Host "No firewall rule found for port $port" -ForegroundColor Yellow
        } else {
            Write-Host "Firewall rule for port ${port}:" -ForegroundColor Green
            $rule | Format-Table DisplayName, Enabled, Direction, Action -AutoSize
        }
    }

    # 5. Socket Test
    Write-Host "\n[Socket Test]" -ForegroundColor Cyan
    foreach ($port in $TestPorts) {
        try {
            $socket = New-Object System.Net.Sockets.TcpClient
            $socket.Connect("127.0.0.1", $port)
            Write-Host "Port $port is reachable via TCP" -ForegroundColor Green
            $socket.Close()
        } catch {
            Write-Host "Port $port is NOT reachable: $($_.Exception.Message)" -ForegroundColor Red
        }
    }
}

# VPN Route Cleanup Function
function Remove-VPNRoutes {
    Write-Host "\n[VPN Route Cleanup]" -ForegroundColor Yellow
    
    # Common VPN route patterns (add more if needed)
    $vpnSubnets = @('10.0.0.0', '192.168.0.0', '172.16.0.0')
    $removedRoutes = @()
    
    # Get current routes
    $routes = route print | Where-Object { $_ -match '^\s+\d+\.\d+\.\d+\.\d+' }
    
    foreach ($route in $routes) {
        $parts = $route -split '\s+' | Where-Object { $_ -ne '' }
        $network = $parts[1]
        $mask = $parts[2]
        
        # Check if route matches VPN patterns
        foreach ($subnet in $vpnSubnets) {
            if ($network -like "$subnet*") {
                try {
                    Write-Host "Removing VPN route: $network $mask" -ForegroundColor Yellow
                    route delete $network mask $mask > $null
                    $removedRoutes += "$network $mask"
                } catch {
                    Write-Host "Failed to remove route ${network} ${mask}: ${_}" -ForegroundColor Red
                }
            }
        }
    }
    
    if ($removedRoutes.Count -gt 0) {
        Write-Host "\nRemoved VPN routes:" -ForegroundColor Cyan
        $removedRoutes | ForEach-Object { Write-Host " - $_" }
        
        # Verify removal
        Write-Host "\n[Route Verification]" -ForegroundColor Cyan
        route print | Select-String $($removedRoutes -join '|') -NotMatch
    } else {
        Write-Host "No VPN routes found to remove" -ForegroundColor Green
    }
}

# Call the diagnostic function at start
Test-NetworkState

Write-Host "--- DIAGNOSIS SECTION ---" -ForegroundColor Cyan

# 1. Show current routing table
Write-Host "\n[Routing Table]"
route print

# 2. Show DNS settings
Write-Host "\n[DNS Settings]"
Get-DnsClientServerAddress | Format-Table -AutoSize

# 3. Show Docker network adapters
Write-Host "\n[Docker Network Adapters]"
Get-NetAdapter | Where-Object {$_.Name -like "*Docker*"} | Format-Table -AutoSize

# 4. Test connectivity to localhost and 127.0.0.1 for each specified port
Write-Host "\n[Connectivity Test]"
foreach ($port in $TestPorts) {
    $localhostResult = Test-NetConnection -ComputerName localhost -Port $port
    $loopbackResult = Test-NetConnection -ComputerName 127.0.0.1 -Port $port
    Write-Host "localhost:$port reachable: $($localhostResult.TcpTestSucceeded)"
    Write-Host "127.0.0.1:$port reachable: $($loopbackResult.TcpTestSucceeded)"
    # Try HTTP GET requests as well
    Try {
        $httpLocalhost = Invoke-WebRequest -Uri "http://localhost:$port" -UseBasicParsing -TimeoutSec 3
        Write-Host "HTTP GET http://localhost:$port succeeded. Status: $($httpLocalhost.StatusCode)" -ForegroundColor Green
    } Catch {
        Write-Host "HTTP GET http://localhost:$port failed: $($_.Exception.Message)" -ForegroundColor Red
    }
    Try {
        $httpLoopback = Invoke-WebRequest -Uri "http://127.0.0.1:$port" -UseBasicParsing -TimeoutSec 3
        Write-Host "HTTP GET http://127.0.0.1:$port succeeded. Status: $($httpLoopback.StatusCode)" -ForegroundColor Green
    } Catch {
        Write-Host "HTTP GET http://127.0.0.1:$port failed: $($_.Exception.Message)" -ForegroundColor Red
    }
}

Write-Host "\n--- FIX SECTION ---" -ForegroundColor Yellow

# 5. Reset DNS to automatic for all active adapters
Write-Host "[Resetting DNS to automatic for all active adapters]"
Get-NetAdapter | Where-Object {$_.Status -eq 'Up'} | ForEach-Object {
    Try {
        Set-DnsClientServerAddress -InterfaceAlias $_.Name -ResetServerAddresses -ErrorAction Stop
        Write-Host "Reset DNS for $($_.Name)" -ForegroundColor Green
    } Catch {
        Write-Host "Failed to reset DNS for $($_.Name): $_" -ForegroundColor Red
    }
}

# 6. Restart Docker network interface (disable/enable DockerNAT if present)
$dockerNAT = Get-NetAdapter | Where-Object {$_.Name -like '*DockerNAT*'}
if ($dockerNAT) {
    Write-Host "[Restarting DockerNAT interface]"
    Disable-NetAdapter -Name $dockerNAT.Name -Confirm:$false
    Start-Sleep -Seconds 2
    Enable-NetAdapter -Name $dockerNAT.Name -Confirm:$false
    Write-Host "DockerNAT interface restarted." -ForegroundColor Green
} else {
    Write-Host "DockerNAT interface not found. Skipping." -ForegroundColor Yellow
}

# 7. Optionally restart Docker Desktop service
if ($RestartDocker) {
    Write-Host "[Restarting Docker Desktop Service]"
    Try {
        Restart-Service -Name com.docker.service -Force -ErrorAction Stop
        Write-Host "Docker Desktop service restarted." -ForegroundColor Green
    } Catch {
        Write-Host "Failed to restart Docker Desktop service: $_" -ForegroundColor Red
    }
}

# Call the VPN route cleanup function
Remove-VPNRoutes

Write-Host "\nScript complete. Try accessing your Docker web apps again. If the issue persists, please reboot your computer." -ForegroundColor Cyan
