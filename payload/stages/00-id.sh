export PATH=/usr/bin:/bin:/usr/sbin:/sbin:$PATH
id
echo "hyperuart_num=$([ -f /opt/etc/HyperUART_IP_Addr ] && tr -cd '0-9' < /opt/etc/HyperUART_IP_Addr)"
echo "dev_ip=$(/usr/bin/vconftool get db/sdk/develop/ip 2>/dev/null | head -1 | cut -d, -f3)"
echo "dev_mode=$(/usr/bin/vconftool get db/sdk/develop/mode 2>/dev/null | head -1 | cut -d, -f3)"
echo "hwduid=$(/usr/bin/vconftool get db/comss/hwduid 2>/dev/null | head -1 | cut -d, -f3)"
