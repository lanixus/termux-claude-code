#!/data/data/com.termux/files/usr/bin/bash
# Banner de inicio de sesion: datos del equipo + como conectarse por SSH.
# Los metodos usados aqui son los que funcionan en Termux SIN root: Android
# bloquea /proc/net y netlink, asi que ifconfig / ip addr no sirven para la IP.

if [ -t 1 ]; then
  B=$'\033[1m'; C=$'\033[36m'; G=$'\033[32m'; Y=$'\033[33m'; D=$'\033[90m'; R=$'\033[31m'; Z=$'\033[0m'
else
  B=; C=; G=; Y=; D=; R=; Z=
fi

lan_ip() {
  local ip
  # curl expone la IP local de la conexion: no requiere permisos de red privilegiados.
  ip=$(curl -s -o /dev/null -w '%{local_ip}' --max-time 3 http://1.1.1.1 2>/dev/null)
  if [ -z "$ip" ]; then
    ip=$(curl -s -o /dev/null -w '%{local_ip}' --max-time 2 http://192.168.1.1 2>/dev/null)
  fi
  if [ -z "$ip" ] && command -v node >/dev/null 2>&1; then
    ip=$(timeout 3 node -e 'const s=require("dgram").createSocket("udp4");s.connect(80,"1.1.1.1",()=>{console.log(s.address().address);s.close()})' 2>/dev/null)
  fi
  [ -n "$ip" ] && printf '%s' "$ip" || printf 'sin red'
}

PORT=$(grep -hoP '^\s*Port\s+\K[0-9]+' "$PREFIX/etc/ssh/sshd_config" "$PREFIX"/etc/ssh/sshd_config.d/*.conf 2>/dev/null | tail -1)
[ -z "$PORT" ] && PORT=8022

USER_N=$(whoami)
IP=$(lan_ip)
MODEL=$(getprop ro.product.model 2>/dev/null)
ANDROID=$(getprop ro.build.version.release 2>/dev/null)
SOC=$(getprop ro.soc.model 2>/dev/null); [ -z "$SOC" ] && SOC=$(getprop ro.hardware 2>/dev/null)
CORES=$(nproc 2>/dev/null)
RAM=$(free -h 2>/dev/null | awk 'NR==2{printf "%s de %s", $3, $2}')
DISK=$(df -h "$HOME" 2>/dev/null | awk 'NR==2{printf "%s libres de %s", $4, $2}')
UP=$(uptime 2>/dev/null | sed -E 's/.*up +//; s/, +load average.*//; s/  +/ /g' | head -1)

# Doble chequeo: pgrep puede dar falso negativo justo durante un reinicio del
# servicio, y sv status es la fuente autoritativa cuando esta supervisado.
if pgrep -x sshd >/dev/null 2>&1 ||
   sv status "$PREFIX/var/service/sshd" 2>/dev/null | grep -q '^run'; then
  SSHD="${G}activo${Z}"
else
  SSHD="${R}detenido${Z}  ${D}(levantalo con: sv up \$PREFIX/var/service/sshd)${Z}"
fi

printf '\n'
printf '  %s────────────────────────────────────────────────%s\n' "$C" "$Z"
printf '   %sTermux%s %s· %s · Android %s%s\n' "$B" "$Z" "$D" "${MODEL:-?}" "${ANDROID:-?}" "$Z"
printf '  %s────────────────────────────────────────────────%s\n' "$C" "$Z"
printf '\n'
printf '   %sCPU%s        %s núcleos · %s\n' "$D" "$Z" "${CORES:-?}" "${SOC:-?}"
printf '   %sRAM%s        %s\n' "$D" "$Z" "${RAM:-?}"
printf '   %sDisco%s      %s\n' "$D" "$Z" "${DISK:-?}"
printf '   %sEncendido%s  hace %s\n' "$D" "$Z" "${UP:-?}"
printf '\n'
printf '   %sSSH%s        %s\n' "$D" "$Z" "$SSHD"
printf '   %sUsuario%s    %s%s%s\n' "$D" "$Z" "$B" "$USER_N" "$Z"
printf '   %sIP local%s   %s%s%s\n' "$D" "$Z" "$B" "$IP" "$Z"
printf '   %sPuerto%s     %s\n' "$D" "$Z" "$PORT"
printf '\n'
printf '   %sConectarse desde otra maquina:%s\n' "$Y" "$Z"
printf '     ssh -p %s %s@%s\n' "$PORT" "$USER_N" "$IP"
printf '   %sTermius%s → Host: %s  ·  Port: %s  ·  Username: %s\n' "$Y" "$Z" "$IP" "$PORT" "$USER_N"
printf '\n'
