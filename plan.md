# FortiClient VPN Docker Networking Fix Plan

## Core Hypothesis
FortiClient VPN modifies network configuration in ways that:
1. Leaves invalid routes post-disconnect
2. Persists corporate DNS settings
3. Disrupts Docker's virtual network interfaces
4. Alters Windows Firewall rules

---

## Phase 1: Immediate Post-VPN-Disconnect Fixes
### 1.1 Route Cleanup
- [ ] **Action**: Delete VPN-added routes
  ```powershell
  route delete 0.0.0.0 mask 0.0.0.0  # Only if VPN added default route
  route delete 10.0.0.0 mask 255.0.0.0  # Example corporate subnet
  ```
- [ ] **Verification**: `route print | findstr 10.0.0.0`

### 1.2 DNS Reset
- [ ] **Action**: Full DNS reset
  ```powershell
  ipconfig /flushdns
  Clear-DnsClientCache
  Set-DnsClientServerAddress -InterfaceAlias "vEthernet (DockerNAT)" -ResetServerAddresses
  ```

### 1.3 Docker Network Reset
- [ ] **Action**: Restart Docker networking components
  ```powershell
  Restart-NetAdapter -Name "vEthernet (DockerNAT)" -Confirm:$false
  docker network prune -f
  ```

### 1.4 Socket Cleanup
- [ ] **Action**: Reset TCP/IP stack
  ```powershell
  netsh int ip reset
  netsh winsock reset
  ```

---

## Phase 2: Prevent VPN from Breaking Networking
### 2.1 Route Persistence
- [ ] **Action**: Add persistent Docker-friendly routes
  ```powershell
  route -p add 172.17.0.0 mask 255.255.0.0 0.0.0.0  # Docker default subnet
  ```

### 2.2 DNS Lock
- [ ] **Action**: Force DNS on Docker interface
  ```powershell
  Set-DnsClientServerAddress -InterfaceAlias "vEthernet (DockerNAT)" -ServerAddresses ("1.1.1.1","8.8.8.8")
  ```

### 2.3 Firewall Rules
- [ ] **Action**: Create dedicated Docker firewall rule
  ```powershell
  New-NetFirewallRule -DisplayName "Docker Local Access" `
    -Direction Inbound -LocalPort 5678 -Protocol TCP `
    -Action Allow -Enabled True
  ```

---

## Phase 3: Automation
### 3.1 VPN Disconnect Hook
- [ ] **Action**: Create scheduled task triggered by FortiClient event
  ```powershell
  $trigger = New-ScheduledTaskTrigger -OnEvent -AtLogon
  $action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-File F:\GithubToolRepos\fixFortinetWin\Fix-FortinetDocker.ps1"
  Register-ScheduledTask -TaskName "Post-VPN-Cleanup" `
    -Trigger $trigger -Action $action -RunLevel Highest
  ```

### 3.2 Docker Network Hardening
- [ ] **Action**: Use Docker restart policies
  ```powershell
  docker update --restart=unless-stopped $(docker ps -q)
  ```

---

## Verification Steps
After each action, test:
```powershell
Test-NetConnection -ComputerName 127.0.0.1 -Port 5678
curl http://localhost:5678/health
```
