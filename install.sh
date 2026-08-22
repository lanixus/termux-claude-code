#!/data/data/com.termux/files/usr/bin/bash
#
# Instalador de Claude Code en Termux (Android).
#
#   curl -fsSL https://raw.githubusercontent.com/lanixus/termux-claude-code/main/install.sh | bash
#
# Si ya hay una instalacion, ofrece un menu: dejarla, actualizarla o cambiarla.

set -uo pipefail

REPO_URL="${TCC_REPO_URL:-https://github.com/lanixus/termux-claude-code.git}"
CLONE_DIR="${TCC_DIR:-$HOME/.termux-claude-code}"
SSH_PORT="${TCC_PORT:-8022}"

if [ -t 1 ]; then
  B=$'\033[1m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; C=$'\033[36m'; D=$'\033[90m'; Z=$'\033[0m'
else
  B=; G=; Y=; R=; C=; D=; Z=
fi
paso() { printf '\n%s==>%s %s%s%s\n' "$C" "$Z" "$B" "$1" "$Z"; }
ok()   { printf '    %s✓%s %s\n' "$G" "$Z" "$1"; }
avis() { printf '    %s!%s %s\n' "$Y" "$Z" "$1"; }
err()  { printf '    %s✗%s %s\n' "$R" "$Z" "$1" >&2; }

# Esto corre en TERMUX, no adentro del proot: ahi no existen `pkg` ni $PREFIX.
# Va antes de las dos fases, no solo en el bootstrap.
if [ -z "${PREFIX:-}" ] || [ ! -x "$PREFIX/bin/pkg" ]; then
  if [ -d /data/data/com.termux ] && [ -f /etc/os-release ]; then
    err "Estás adentro del Ubuntu de proot-distro, no en Termux."
    printf '      Salí con %sexit%s y volvé a correrlo desde Termux.\n' "$B" "$Z" >&2
  else
    err "Esto se ejecuta dentro de Termux, en Android."
  fi
  exit 1
fi

# ─────────────────────────────────────────────────────────────────────────
# Fase 1: bootstrap. Con "curl | bash", bash lee el script DESDE stdin, asi
# que no se puede preguntar nada sin romperlo: clonamos y re-ejecutamos desde
# archivo, con stdin en la terminal.
# ─────────────────────────────────────────────────────────────────────────
if [ "${1:-}" != "--local" ]; then
  paso "Preparando"
  command -v git >/dev/null 2>&1 || { pkg install -y git >/dev/null 2>&1 || pkg install -y git; }
  command -v git >/dev/null 2>&1 || { err "No se pudo instalar git."; exit 1; }
  ok "git disponible"

  if [ -d "$CLONE_DIR/.git" ]; then
    git -C "$CLONE_DIR" pull --ff-only >/dev/null 2>&1 && ok "repositorio actualizado" || avis "no se pudo actualizar, uso la copia local"
  else
    git clone --depth 1 "$REPO_URL" "$CLONE_DIR" >/dev/null 2>&1 \
      && ok "repositorio clonado en $CLONE_DIR" \
      || { err "No se pudo clonar $REPO_URL"; exit 1; }
  fi

  # No alcanza con que /dev/tty exista: sin terminal de control el nodo esta
  # pero no se puede abrir. Hay que probar la apertura de verdad.
  if ! : 2>/dev/null </dev/tty; then
    err "Necesito una terminal interactiva para preguntarte la contraseña."
    printf '      Ejecutalo asi:  %sbash %s/install.sh --local%s\n' "$B" "$CLONE_DIR" "$Z" >&2
    exit 1
  fi
  exec bash "$CLONE_DIR/install.sh" --local < /dev/tty
  err "No se pudo re-ejecutar el instalador."; exit 1
fi

# ─────────────────────────────────────────────────────────────────────────
# Fase 2
# ─────────────────────────────────────────────────────────────────────────
SELF="${BASH_SOURCE[0]:-$CLONE_DIR/install.sh}"
SCRIPTS="$(cd "$(dirname "$SELF")" 2>/dev/null && pwd)/scripts"
[ -d "$SCRIPTS" ] || { err "No encuentro scripts/ junto al instalador ($SELF)."; exit 1; }

UBU_NUEVO="$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs"
UBU_VIEJO="$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu"

hay_ubuntu()  { [ -d "$UBU_NUEVO" ] || [ -d "$UBU_VIEJO" ]; }
hay_previa()  { [ -x "$PREFIX/etc/termux-motd.sh" ] || [ -f "$HOME/.ssh/force-router.sh" ]; }
modo_actual() {
  if grep -q 'proot-distro login ubuntu' "$HOME/.bashrc" 2>/dev/null; then echo ubuntu; else echo termux; fi
}

# ── piezas reutilizables ──────────────────────────────────────────────────
pedir_password() {
  local PW PW2
  printf '    %sEnter para dejar la actual sin cambios.%s\n' "$D" "$Z"
  while :; do
    printf '    Contraseña: '; read -rs PW; printf '\n'
    [ -z "$PW" ] && { avis "sin cambios en la contraseña"; return; }
    printf '    Repetila:   '; read -rs PW2; printf '\n'
    [ "$PW" = "$PW2" ] && break
    err "No coinciden, probá de nuevo."
  done
  printf '%s\n%s\n' "$PW" "$PW" | passwd >/dev/null 2>&1 && ok "contraseña configurada" || err "passwd falló"
}

pedir_pubkey() {
  local K
  printf '    Pegá una clave publica, o enter para omitir.\n    > '; read -r K
  [ -z "$K" ] && return
  mkdir -p "$HOME/.ssh"; chmod 700 "$HOME/.ssh"
  if grep -qxF "$K" "$HOME/.ssh/authorized_keys" 2>/dev/null; then
    ok "esa clave ya estaba autorizada"
  else
    printf '%s\n' "$K" >> "$HOME/.ssh/authorized_keys"
    chmod 600 "$HOME/.ssh/authorized_keys"; ok "clave agregada"
  fi
}

aplicar_base() {
  paso "Paquetes base"
  # Reinstalar openssh estando conectado por SSH reinicia el demonio y te tira
  # la sesion: por eso solo se instala lo que falta.
  local falta="" p
  command -v sshd >/dev/null 2>&1 || falta="$falta openssh"
  command -v sv   >/dev/null 2>&1 || falta="$falta termux-services"
  command -v curl >/dev/null 2>&1 || falta="$falta curl"
  command -v git  >/dev/null 2>&1 || falta="$falta git"
  if [ -z "$falta" ]; then ok "ya estaban todos (nada que reinstalar)"; return; fi
  pkg update -y >/dev/null 2>&1 || avis "pkg update dio error, sigo"
  for p in $falta; do
    pkg install -y "$p" >/dev/null 2>&1 && ok "$p instalado" || err "fallo instalando $p"
  done
}

aplicar_sshd() {
  paso "Servidor SSH"
  mkdir -p "$PREFIX/var/service"
  export SVDIR="$PREFIX/var/service" LOGDIR="$PREFIX/var/log"
  # setsid+nohup: lanzado desde una sesion SSH que luego se cae, el supervisor
  # NO debe morir con ella (pasa con "( ... & )" a secas).
  if ! pgrep -f "[r]unsvdir" >/dev/null 2>&1; then
    setsid nohup service-daemon start >/dev/null 2>&1 </dev/null &
    sleep 3
  fi
  pgrep -f "[r]unsvdir" >/dev/null 2>&1 && ok "supervisor de servicios activo" || avis "no arrancó el supervisor"

  sv-enable sshd >/dev/null 2>&1
  local RUNF="$PREFIX/var/service/sshd/run"
  if [ -d "$PREFIX/var/service/sshd" ] && ! grep -q termux-wake-lock "$RUNF" 2>/dev/null; then
    printf '#!%s/bin/sh\ntermux-wake-lock\nexec sshd -D -e 2>&1\n' "$PREFIX" > "$RUNF"
    chmod 700 "$RUNF"; ok "wake-lock enganchado al arranque del sshd"
  fi
  mkdir -p "$PREFIX/etc/ssh/sshd_config.d"
  printf 'ClientAliveInterval 20\nClientAliveCountMax 15\nTCPKeepAlive yes\n' \
    > "$PREFIX/etc/ssh/sshd_config.d/98-keepalive.conf"
  ok "keepalives (tolera los baches del wifi al dormirse)"

  sv up "$PREFIX/var/service/sshd" >/dev/null 2>&1; sleep 2
  if ! sv status "$PREFIX/var/service/sshd" 2>/dev/null | grep -q '^run'; then
    avis "había un sshd fuera de supervisión, lo reemplazo"
    pkill -x sshd 2>/dev/null; sleep 3
    sv up "$PREFIX/var/service/sshd" >/dev/null 2>&1; sleep 2
  fi
  termux-wake-lock 2>/dev/null
  sv status "$PREFIX/var/service/sshd" 2>/dev/null | grep -q '^run' \
    && ok "sshd supervisado y activo en el puerto $SSH_PORT" \
    || avis "revisá: SVDIR=\$PREFIX/var/service sv status sshd"
}

aplicar_motd() {
  paso "Banner de inicio"
  install -m 700 "$SCRIPTS/motd.sh" "$PREFIX/etc/termux-motd.sh"
  touch "$HOME/.hushlogin"; ok "instalado"
}

aplicar_boot() {
  paso "Arranque tras reiniciar"
  mkdir -p "$HOME/.termux/boot"
  install -m 700 "$SCRIPTS/boot-start-services.sh" "$HOME/.termux/boot/start-services.sh"
  ok "script listo en ~/.termux/boot/"
  avis "requiere la app Termux:Boot (misma fuente que Termux) y abrirla una vez"
}

instalar_ubuntu() {
  paso "proot-distro + Ubuntu"
  command -v proot-distro >/dev/null 2>&1 || { pkg install -y proot-distro >/dev/null 2>&1 && ok "proot-distro"; }
  if hay_ubuntu; then ok "Ubuntu ya estaba instalado"; return 0; fi
  printf '    Descargando Ubuntu, esto tarda...\n'
  proot-distro install ubuntu && { ok "Ubuntu instalado"; return 0; }
  err "falló la instalación de Ubuntu"; return 1
}

instalar_claude() {
  paso "Node.js dentro de Ubuntu"
  # NodeSource en vez del npm de Ubuntu: ese arrastra ~35 paquetes node-* y
  # muere por falta de memoria cuando Android limita la app en segundo plano.
  proot-distro login ubuntu -- bash -c '
    set -e
    export DEBIAN_FRONTEND=noninteractive
    if ! command -v node >/dev/null 2>&1; then
      apt-get update -qq
      apt-get install -y -qq curl ca-certificates >/dev/null
      curl -fsSL https://deb.nodesource.com/setup_22.x | bash - >/dev/null 2>&1
      apt-get install -y -qq nodejs >/dev/null
    fi
    node --version' 2>/dev/null | tail -1 | grep -q '^v' && ok "node listo" || avis "revisá node"

  paso "Claude Code dentro de Ubuntu"
  proot-distro login ubuntu -- bash -c '
    set -e
    npm install -g @anthropic-ai/claude-code >/dev/null 2>&1 || true
    D=$(npm root -g)/@anthropic-ai/claude-code
    # Si npm bloquea el postinstall, el binario nativo no se coloca: a mano.
    if ! "$(npm prefix -g)/bin/claude" --version >/dev/null 2>&1; then
      (cd "$D" && node install.cjs) >/dev/null 2>&1 || true
    fi
    printf "export PATH=%s/bin:\$PATH\n" "$(npm prefix -g)" > /etc/profile.d/npm-global.sh
    chmod +x /etc/profile.d/npm-global.sh
    "$(npm prefix -g)/bin/claude" --version' 2>/dev/null | tail -1 | grep -q "Claude Code" \
    && ok "Claude Code instalado" || avis "Claude Code no quedó verificado"

  if [ ! -x "$PREFIX/bin/ubuntu" ]; then
    printf '#!%s/bin/sh\nexec proot-distro login ubuntu "$@"\n' "$PREFIX" > "$PREFIX/bin/ubuntu"
    chmod 700 "$PREFIX/bin/ubuntu"; ok "atajo 'ubuntu' creado"
  fi
}

aplicar_router() {
  paso "Ruteo de sesiones SSH hacia Ubuntu"
  mkdir -p "$HOME/.ssh"; chmod 700 "$HOME/.ssh"
  [ -f "$HOME/.ssh/force-router.sh" ] && cp "$HOME/.ssh/force-router.sh" "$HOME/.ssh/force-router.bak"
  install -m 700 "$SCRIPTS/force-router.sh" "$HOME/.ssh/force-router.sh"
  printf 'ForceCommand %s/.ssh/force-router.sh\n' "$HOME" > "$PREFIX/etc/ssh/sshd_config.d/99-force-ubuntu.conf"
  if sshd -t 2>/dev/null; then
    sv restart "$PREFIX/var/service/sshd" >/dev/null 2>&1
    ok "router activo (SFTP nativo, comandos en Ubuntu)"
  else
    rm -f "$PREFIX/etc/ssh/sshd_config.d/99-force-ubuntu.conf"
    err "config de sshd inválida: revertí el router para no dejarte sin acceso"
  fi
}

quitar_router() {
  rm -f "$PREFIX/etc/ssh/sshd_config.d/99-force-ubuntu.conf"
  sshd -t 2>/dev/null && sv restart "$PREFIX/var/service/sshd" >/dev/null 2>&1
  ok "las sesiones SSH ahora caen en Termux plano"
}

escribir_bashrc() {   # $1 = ubuntu | termux
  local BRC="$HOME/.bashrc"
  [ -f "$BRC" ] && cp "$BRC" "$BRC.bak-$(date +%s)"
  {
    echo 'case $- in *i*) ;; *) return ;; esac'
    echo ''
    echo '# Servicios primero, para que el SSH esté arriba antes de cualquier salto.'
    echo 'if [ -z "$INSIDE_PROOT" ]; then'
    echo '  export SVDIR=$PREFIX/var/service LOGDIR=$PREFIX/var/log'
    echo '  (service-daemon start >/dev/null 2>&1 &)'
    echo '  [ -x $PREFIX/etc/termux-motd.sh ] && $PREFIX/etc/termux-motd.sh'
    echo 'fi'
    if [ "$1" = "ubuntu" ]; then
      echo ''
      echo '# Entrar a Ubuntu (ahí corre claude). INSIDE_PROOT evita recursión: adentro'
      echo '# del proot el HOME es el mismo y este archivo se vuelve a leer.'
      echo '# Para no entrar automáticamente: TERMUX_PLANO=1 bash'
      echo 'if [ -z "$INSIDE_PROOT" ] && [ -z "$TERMUX_PLANO" ] && [ -t 0 ] && [ -t 1 ] &&'
      echo '   command -v proot-distro >/dev/null 2>&1; then'
      echo '  # Sin exec a propósito: al salir de Ubuntu volvés a Termux en vez de'
      echo '  # que se cierre toda la sesión. Es la vía de escape para mantenimiento.'
      echo '  proot-distro login ubuntu'
      echo '  printf "\n  Saliste de Ubuntu, estás en Termux.\n  Volver: ubuntu   ·   Cerrar: exit\n\n"'
      echo 'fi'
    fi
  } > "$BRC"
  printf '[ -f ~/.bashrc ] && . ~/.bashrc\n' > "$HOME/.bash_profile"
}

resumen() {
  paso "Listo"
  sleep 2   # que el sshd reiniciado vuelva antes de reportar su estado
  [ -x "$PREFIX/etc/termux-motd.sh" ] && "$PREFIX/etc/termux-motd.sh"
  if [ "$(modo_actual)" = "ubuntu" ]; then
    printf '   %sAl abrir Termux entrás a Ubuntu. Salís con %sexit%s%s y volvés con %subuntu%s\n' "$D" "$Z$B" "$Z" "$D" "$Z$B" "$Z"
    printf '   %sPara usar Claude Code: escribí %sclaude%s\n\n' "$D" "$Z$B" "$Z"
  else
    printf '   %sAl abrir Termux te quedás en Termux. Entrás a Ubuntu con %subuntu%s\n\n' "$D" "$Z$B" "$Z"
  fi
}

instalacion_completa() {
  paso "Contraseña para SSH"
  printf '    Se usa para entrar por contraseña (Termius, ssh).\n'
  pedir_password
  paso "Clave publica SSH (opcional)"
  pedir_pubkey

  paso "¿Instalar Ubuntu + Claude Code?"
  printf '    Claude Code NO corre nativo en Termux: el paquete npm no publica binario\n'
  printf '    para Android/Bionic. Se instala un Ubuntu con proot-distro (glibc real).\n'
  printf '    %sOcupa ~1 GB y tarda bastante según tu conexión.%s\n' "$D" "$Z"
  printf '    Instalar? [S/n] '; read -r RESP
  local CON_UBUNTU=1
  case "${RESP:-s}" in [nN]*) CON_UBUNTU=0 ;; esac

  aplicar_base; aplicar_sshd; aplicar_motd; aplicar_boot
  if [ "$CON_UBUNTU" = "1" ] && instalar_ubuntu; then
    instalar_claude; aplicar_router; escribir_bashrc ubuntu
  else
    escribir_bashrc termux
  fi
  resumen
}

menu_cambiar() {
  while :; do
    local M; M=$(modo_actual)
    paso "Cambiar configuración"
    printf '    1) Al abrir Termux: %s\n' "$([ "$M" = ubuntu ] && echo "entrar a Ubuntu  ${D}(cambiar a: quedarme en Termux)${Z}" || echo "quedarme en Termux  ${D}(cambiar a: entrar a Ubuntu)${Z}")"
    printf '    2) Sesiones SSH: %s\n' "$([ -f "$PREFIX/etc/ssh/sshd_config.d/99-force-ubuntu.conf" ] && echo "van a Ubuntu  ${D}(cambiar a: Termux plano)${Z}" || echo "van a Termux  ${D}(cambiar a: Ubuntu)${Z}")"
    printf '    3) Cambiar la contraseña SSH\n'
    printf '    4) Agregar una clave pública\n'
    printf '    5) Volver\n'
    printf '    > '; read -r OP
    case "$OP" in
      1) if [ "$M" = ubuntu ]; then escribir_bashrc termux; ok "al abrir Termux te quedás en Termux"
         else
           if hay_ubuntu; then escribir_bashrc ubuntu; ok "al abrir Termux entrás a Ubuntu"
           else err "no hay Ubuntu instalado"; fi
         fi ;;
      2) if [ -f "$PREFIX/etc/ssh/sshd_config.d/99-force-ubuntu.conf" ]; then quitar_router
         else
           if hay_ubuntu; then aplicar_router; else err "no hay Ubuntu instalado"; fi
         fi ;;
      3) paso "Contraseña para SSH"; pedir_password ;;
      4) paso "Clave publica"; pedir_pubkey ;;
      5) return ;;
      *) avis "opción inválida" ;;
    esac
  done
}

# ── flujo principal ───────────────────────────────────────────────────────
printf '\n%s  Termux · Claude Code%s\n' "$B" "$Z"
printf '%s  Usuario: %s%s%s\n' "$D" "$Z$B" "$(whoami)" "$Z"

if ! hay_previa; then
  instalacion_completa
  exit 0
fi

paso "Ya hay una instalación"
printf '    %sUbuntu: %s   ·   Al abrir Termux: %s%s\n' "$D" \
  "$(hay_ubuntu && echo instalado || echo 'no instalado')" \
  "$([ "$(modo_actual)" = ubuntu ] && echo 'entra a Ubuntu' || echo 'queda en Termux')" "$Z"
printf '\n    1) Dejar todo como está\n'
printf '    2) Actualizar   %s(reinstala scripts y reaplica la configuración)%s\n' "$D" "$Z"
printf '    3) Cambiar configuración\n'
printf '    > '; read -r OP

case "$OP" in
  2)
    aplicar_base; aplicar_sshd; aplicar_motd; aplicar_boot
    if hay_ubuntu; then
      instalar_claude; aplicar_router; escribir_bashrc "$(modo_actual)"
    else
      escribir_bashrc termux
    fi
    resumen
    ;;
  3) menu_cambiar; resumen ;;
  *) printf '\n    No toqué nada.\n\n' ;;
esac
