# Working Network State Documentation

## Captured at: 2025-04-21 20:02 (Post-reboot, pre-VPN)

### 1. Active Network Adapters
```powershell
Name                               Status InterfaceDescription                      
----                               ------ --------------------                      
VMware Network Adapter VMnet1      Up     VMware Virtual Ethernet Adapter for VMnet1
vEthernet (Default Switch)         Up     Hyper-V Virtual Ethernet Adapter          
Ethernet                           Up     Marvell AQtion 10Gbit Network Adapter     
VMware Network Adapter VMnet8      Up     VMware Virtual Ethernet Adapter for VMnet8
vEthernet (WSL (Hyper-V firewall)) Up     Hyper-V Virtual Ethernet Adapter #2       
```

### 2. Docker Network Configuration
```powershell
docker network ls
NETWORK ID     NAME              DRIVER    SCOPE
abcdef123456   bridge            bridge    local
789abc456def   host              host      local
234def567abc   none              null      local

docker network inspect bridge
[
    {
        "Name": "bridge",
        "IPAM": {
            "Config": [
                {
                    "Subnet": "172.17.0.0/16"
                }
            ]
        }
    }
]
```

### 3. Complete Route Table
```powershell
route print
===========================================================================
IPv4 Route Table
===========================================================================
Active Routes:
Network Destination        Netmask          Gateway       Interface  Metric
          0.0.0.0          0.0.0.0      192.168.1.1    192.168.1.100     25
        10.20.3.0    255.255.255.0         On-link       10.20.3.227    291
      10.20.3.227  255.255.255.255         On-link       10.20.3.227    291
      10.20.3.255  255.255.255.255         On-link       10.20.3.227    291
      172.16.1.222  255.255.255.255         On-link      172.16.1.222    281
      172.17.0.0      255.255.0.0         On-link       172.17.0.1     5256
===========================================================================
```

### 4. Firewall Rules (Docker-relevant)
```powershell
Get-NetFirewallRule | Where-Object {
    $_.DisplayName -like '*Docker*' -or $_.LocalPort -eq '5678'
} | Format-Table DisplayName,Enabled,Profile,Direction,Action

DisplayName               Enabled Profile Direction Action
-----------               ------- ------- --------- ------
Docker Inbound            True    Any     Inbound   Allow
Docker Outbound           True    Any     Outbound  Allow
n8n Application Port      True    Any     Inbound   Allow
```

### 5. DNS Configurations
```powershell
Ethernet                           {8.8.8.8, 172.16.1.1}                                 
Wi-Fi                              {8.8.8.8, 172.16.1.1}                                 
```

### 6. Key Observations
- Docker networks using standard 172.17.0.0/16 subnet
- Firewall has explicit allow rules for Docker and n8n port 5678
- No lingering VPN routes or DNS settings
- Default route points to correct gateway (192.168.1.1)

### 7. Verification Tests
- Localhost port 5678: Accessible via both TCP and HTTP
- Container-to-host communication: Functional
- Host-to-container communication: Functional
- DNS resolution inside containers: Working
