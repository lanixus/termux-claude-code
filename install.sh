#!/data/data/com.termux/files/usr/bin/bash
#
# Instalador de Claude Code en Termux (Android), desde cero.
#
#   curl -fsSL https://raw.githubusercontent.com/lanixus/termux-claude-code/main/install.sh | bash
#
# Es idempotente: se puede volver a correr sin romper nada.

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

# ─────────────────────────────────────────────────────────────────────────
# Esto corre en TERMUX, no adentro del proot. Sin este chequeo, invocarlo con
# --local desde Ubuntu falla a medias: ahi no existen `pkg` ni $PREFIX.
# Tiene que estar antes de las dos fases, no solo en el bootstrap.
# ─────────────────────────────────────────────────────────────────────────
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
# Fase 1: bootstrap. Cuando se corre con "curl | bash", bash lee el script
# DESDE stdin, asi que no se puede pedir datos al usuario sin romperlo.
# Por eso clonamos y re-ejecutamos desde archivo, con stdin en la terminal.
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
  # Si exec falla no hay que seguir de largo: la fase 2 no puede correr aca.
  err "No se pudo re-ejecutar el instalador."; exit 1
fi

# ─────────────────────────────────────────────────────────────────────────
# Fase 2: instalacion interactiva
# ─────────────────────────────────────────────────────────────────────────
# Con "curl | bash" BASH_SOURCE viene vacio, de ahi el respaldo al clon.
SELF="${BASH_SOURCE[0]:-$CLONE_DIR/install.sh}"
SCRIPTS="$(cd "$(dirname "$SELF")" 2>/dev/null && pwd)/scripts"
if [ ! -d "$SCRIPTS" ]; then
  err "No encuentro scripts/ junto al instalador ($SELF)."
  exit 1
fi

printf '\n%s  Termux · Claude Code · instalacion%s\n' "$B" "$Z"
printf '%s  Usuario de este dispositivo: %s%s%s\n' "$D" "$Z$B" "$(whoami)" "$Z"

# ── contraseña ──
paso "Contraseña para SSH"
printf '    %sSe usa para entrar por contraseña (Termius, ssh). Si preferís solo\n' "$D"
printf '    clave publica, podés dejarla vacía y saltear este paso.%s\n' "$Z"
PW=""
while :; do
  printf '    Contraseña (enter para saltear): '; read -rs PW; printf '\n'
  [ -z "$PW" ] && { avis "sin cambios en la contraseña"; break; }
  printf '    Repetila: '; read -rs PW2; printf '\n'
  [ "$PW" = "$PW2" ] && break
  err "No coinciden, probá de nuevo."
done
if [ -n "$PW" ]; then
  if printf '%s\n%s\n' "$PW" "$PW" | passwd >/dev/null 2>&1; then ok "contraseña configurada"; else err "passwd fallo"; fi
fi
unset PW PW2

# ── clave publica ──
paso "Clave publica SSH (opcional)"
printf '    Pegá una clave publica para entrar sin contraseña, o enter para omitir.\n'
printf '    > '; read -r PUBKEY
if [ -n "$PUBKEY" ]; then
  mkdir -p "$HOME/.ssh"; chmod 700 "$HOME/.ssh"
  if grep -qxF "$PUBKEY" "$HOME/.ssh/authorized_keys" 2>/dev/null; then
    ok "esa clave ya estaba autorizada"
  else
    printf '%s\n' "$PUBKEY" >> "$HOME/.ssh/authorized_keys"
    chmod 600 "$HOME/.ssh/authorized_keys"; ok "clave agregada"
  fi
fi

# ── que instalar ──
paso "¿Instalar Ubuntu + Claude Code?"
printf '    Claude Code NO corre nativo en Termux: el paquete npm no publica binario\n'
printf '    para Android/Bionic. Se instala un Ubuntu con proot-distro (glibc real).\n'
printf '    %sOcupa ~1 GB y tarda bastante segun tu conexion.%s\n' "$D" "$Z"
printf '    Instalar? [S/n] '; read -r RESP
case "${RESP:-s}" in [nN]*) CON_UBUNTU=0 ;; *) CON_UBUNTU=1 ;; esac

# ── paquetes base ──
paso "Paquetes base"
# Reinstalar openssh estando conectado por SSH reinicia el demonio y te tira la
# sesion: por eso solo se instala lo que falta.
falta=""
command -v sshd >/dev/null 2>&1 || falta="$falta openssh"
command -v sv   >/dev/null 2>&1 || falta="$falta termux-services"
command -v curl >/dev/null 2>&1 || falta="$falta curl"
command -v git  >/dev/null 2>&1 || falta="$falta git"
if [ -n "$falta" ]; then
  pkg update -y >/dev/null 2>&1 || avis "pkg update dio error, sigo"
  for p in $falta; do
    if pkg install -y "$p" >/dev/null 2>&1; then ok "$p instalado"; else err "fallo instalando $p"; fi
  done
else
  ok "ya estaban todos (nada que reinstalar)"
fi

# ── sshd como servicio, con wake-lock ──
paso "Servidor SSH"
mkdir -p "$PREFIX/var/service"
export SVDIR="$PREFIX/var/service" LOGDIR="$PREFIX/var/log"
# setsid+nohup: si esto se lanza desde una sesion SSH que despues se cae, el
# supervisor NO debe morir con ella (pasa con "( ... & )" a secas).
if ! pgrep -f "[r]unsvdir" >/dev/null 2>&1; then
  setsid nohup service-daemon start >/dev/null 2>&1 </dev/null &
  sleep 3
fi
pgrep -f "[r]unsvdir" >/dev/null 2>&1 && ok "supervisor de servicios activo" || avis "no arranco el supervisor"

sv-enable sshd >/dev/null 2>&1
RUNF="$PREFIX/var/service/sshd/run"
if [ -d "$PREFIX/var/service/sshd" ] && ! grep -q termux-wake-lock "$RUNF" 2>/dev/null; then
  # El wake-lock evita que Android congele el CPU con la pantalla apagada
  # y corte las sesiones SSH.
  printf '#!%s/bin/sh\ntermux-wake-lock\nexec sshd -D -e 2>&1\n' "$PREFIX" > "$RUNF"
  chmod 700 "$RUNF"
  ok "wake-lock enganchado al arranque del sshd"
fi

mkdir -p "$PREFIX/etc/ssh/sshd_config.d"
printf 'ClientAliveInterval 20\nClientAliveCountMax 15\nTCPKeepAlive yes\n' \
  > "$PREFIX/etc/ssh/sshd_config.d/98-keepalive.conf"
ok "keepalives (tolera los baches del wifi al dormirse)"

sv up "$PREFIX/var/service/sshd" >/dev/null 2>&1
sleep 2
if ! sv status "$PREFIX/var/service/sshd" 2>/dev/null | grep -q '^run'; then
  # Un sshd arrancado a mano retiene el puerto y el supervisado no puede bindear.
  avis "habia un sshd fuera de supervision, lo reemplazo"
  pkill -x sshd 2>/dev/null
  sleep 3
  sv up "$PREFIX/var/service/sshd" >/dev/null 2>&1
  sleep 2
fi
termux-wake-lock 2>/dev/null
sv status "$PREFIX/var/service/sshd" 2>/dev/null | grep -q '^run' \
  && ok "sshd supervisado y activo en el puerto $SSH_PORT" \
  || avis "revisá: SVDIR=\$PREFIX/var/service sv status sshd"

# ── banner de inicio ──
paso "Banner de inicio de sesion"
install -m 700 "$SCRIPTS/motd.sh" "$PREFIX/etc/termux-motd.sh"
touch "$HOME/.hushlogin"
ok "instalado"

# ── arranque tras reinicio ──
paso "Arranque automatico tras reiniciar"
mkdir -p "$HOME/.termux/boot"
install -m 700 "$SCRIPTS/boot-start-services.sh" "$HOME/.termux/boot/start-services.sh"
ok "script listo en ~/.termux/boot/"
avis "requiere instalar la app Termux:Boot (misma fuente que Termux) y abrirla una vez"

# ── Ubuntu + Claude Code ──
if [ "$CON_UBUNTU" = "1" ]; then
  paso "Instalando proot-distro + Ubuntu"
  pkg install -y proot-distro >/dev/null 2>&1 && ok "proot-distro"
  # Aceptar los dos layouts de proot-distro (containers/ es el nuevo).
  if [ -d "$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs" ] ||
     [ -d "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu" ]; then
    ok "Ubuntu ya estaba instalado"
  else
    printf '    Descargando Ubuntu, esto tarda...\n'
    proot-distro install ubuntu && ok "Ubuntu instalado" || { err "fallo la instalacion de Ubuntu"; CON_UBUNTU=0; }
  fi
fi

if [ "$CON_UBUNTU" = "1" ]; then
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
    node --version' 2>/dev/null | tail -1 | grep -q '^v' && ok "node listo" || avis "revisá la instalacion de node"

  paso "Claude Code dentro de Ubuntu"
  proot-distro login ubuntu -- bash -c '
    set -e
    npm install -g @anthropic-ai/claude-code >/dev/null 2>&1 || true
    D=$(npm root -g)/@anthropic-ai/claude-code
    # Si npm bloquea el postinstall, el binario nativo no se coloca: correrlo a mano.
    if ! "$(npm prefix -g)/bin/claude" --version >/dev/null 2>&1; then
      (cd "$D" && node install.cjs) >/dev/null 2>&1 || true
    fi
    printf "export PATH=%s/bin:\$PATH\n" "$(npm prefix -g)" > /etc/profile.d/npm-global.sh
    chmod +x /etc/profile.d/npm-global.sh
    "$(npm prefix -g)/bin/claude" --version' 2>/dev/null | tail -1 | grep -q "Claude Code" \
    && ok "Claude Code instalado" || avis "Claude Code no quedo verificado, revisá manualmente"

  # Atajo para volver a entrar despues de salir.
  if [ ! -x "$PREFIX/bin/ubuntu" ]; then
    printf '#!%s/bin/sh\nexec proot-distro login ubuntu "$@"\n' "$PREFIX" > "$PREFIX/bin/ubuntu"
    chmod 700 "$PREFIX/bin/ubuntu"
    ok "atajo 'ubuntu' creado"
  fi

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
    err "config de sshd invalida: revertí el router para no dejarte sin acceso"
  fi
fi

# ── bashrc ──
paso "Shell de inicio"
BRC="$HOME/.bashrc"
[ -f "$BRC" ] && cp "$BRC" "$BRC.bak-$(date +%s)"
{
  echo 'case $- in *i*) ;; *) return ;; esac'
  echo ''
  echo '# Servicios primero, para que el SSH este arriba antes de cualquier salto.'
  echo 'if [ -z "$INSIDE_PROOT" ]; then'
  echo '  export SVDIR=$PREFIX/var/service LOGDIR=$PREFIX/var/log'
  echo '  (service-daemon start >/dev/null 2>&1 &)'
  echo '  [ -x $PREFIX/etc/termux-motd.sh ] && $PREFIX/etc/termux-motd.sh'
  echo 'fi'
  echo ''
  if [ "$CON_UBUNTU" = "1" ]; then
    echo '# Entrar a Ubuntu (ahi corre claude). INSIDE_PROOT evita recursion: adentro'
    echo '# del proot el HOME es el mismo y este archivo se vuelve a leer.'
    echo '# Para no entrar automaticamente: TERMUX_PLANO=1 bash'
    echo 'if [ -z "$INSIDE_PROOT" ] && [ -z "$TERMUX_PLANO" ] && [ -t 0 ] && [ -t 1 ] &&'
    echo '   command -v proot-distro >/dev/null 2>&1; then'
    echo '  # Sin exec a proposito: al salir de Ubuntu volves a Termux en vez de'
    echo '  # que se cierre toda la sesion. Es la via de escape para mantenimiento.'
    echo '  proot-distro login ubuntu'
    echo '  printf "\n  Saliste de Ubuntu, estas en Termux.\n  Volver: ubuntu   .   Cerrar: exit\n\n"'
    echo 'fi'
  fi
} > "$BRC"
printf '[ -f ~/.bashrc ] && . ~/.bashrc\n' > "$HOME/.bash_profile"
ok "configurado"

paso "Listo"
sleep 2   # dar tiempo a que el sshd reiniciado vuelva antes de reportar su estado
[ -x "$PREFIX/etc/termux-motd.sh" ] && "$PREFIX/etc/termux-motd.sh"
if [ "$CON_UBUNTU" = "1" ]; then
  printf '   %sAl abrir Termux caés en Ubuntu. Para Termux plano: %sTERMUX_PLANO=1 bash%s\n' "$D" "$Z$B" "$Z"
  printf '   %sPara usar Claude Code: escribí %sclaude%s\n\n' "$D" "$Z$B" "$Z"
fi
