# VPN Connected State Documentation

## Captured at: 2025-04-21 20:07 (During VPN Connection)

### 1. VPN-Specific Changes

**New Network Adapters**:
```powershell
Ethernet 3                         Up      Fortinet SSL VPN Virtual Ethernet Adapter
Ethernet 2                         Disconnected Fortinet Virtual Ethernet Adapter
```

**Added Routes**:
```
10.10.0.0/21       -> VPN Gateway (172.20.98.13)
10.10.233.0/24    -> VPN Gateway
10.11.32.0/22     -> VPN Gateway
10.20.0.0/23      -> VPN Gateway
```

**DNS Changes**:
```powershell
All adapters now include VPN DNS servers: {172.20.0.1, 192.168.16.1}
```

### 2. Docker Network Impact

**Connectivity Test**:
```powershell
Test-NetConnection -ComputerName localhost -Port 5678
# Result: Failed (VPN firewall blocking?)

docker exec container_name curl -I http://host.docker.internal:5678
# Result: Connection refused
```

### 3. Comparison with Working State

| Component       | Working State | VPN Connected State |
|----------------|---------------|---------------------|
| Default Gateway | 192.168.1.1   | 172.16.1.1          |
| DNS Servers    | 8.8.8.8       | 172.20.0.1          |
| Docker Access  | Accessible    | Blocked             |
| Route Count    | 15            | 130+                |

### 4. Key Observations
- VPN added 100+ routes for corporate networks
- DNS completely taken over by VPN servers
- Docker bridge network still exists but connectivity fails
- Default gateway changed to VPN endpoint

### 5. Next Steps for Diagnostics
After VPN disconnect, we'll check for:
1. Lingering VPN routes
2. DNS server persistence 
3. Gateway restoration
4. Docker adapter reconnection
