#!/data/data/com.termux/files/usr/bin/bash
# Router de sesiones SSH para que Claude Desktop pueda operar contra Termux.
#
# Reparto (verificado empiricamente):
#   SFTP     -> sftp-server NATIVO. El de Ubuntu muere bajo proot: prctl(PR_SET_DUMPABLE)
#               no esta emulado y OpenSSH aborta ("unable to make the process undumpable").
#   --serve  -> adentro de Ubuntu pero DESACOPLADO de la sesion SSH (setsid + nohup +
#               --no-kill-on-exit). Por defecto proot corre con --kill-on-exit y mataba
#               al daemon apenas terminaba la sesion que lo lanzo -> el handshake RPC
#               moria con "RPC transport closed during capability handshake".
#   --bridge -> NATIVO. Es solo un relay stdio<->socket y el binario es Go estatico;
#               evita el overhead de proot en el camino de datos.
#   resto    -> adentro de Ubuntu (glibc). Ahi el server detecta linux-arm64 y baja el
#               CLI correcto, y ahi corre el CLI (271MB, glibc: no corre en Bionic).
#
# Las rutas coinciden entre canales porque el home de Termux es visible adentro del
# proot en la MISMA ruta absoluta y las sesiones de Ubuntu usan HOME apuntando ahi.
#
# Escape hatch: prefijo __termux__ ejecuta en Termux plano (mantenimiento).

PREFIX=/data/data/com.termux/files/usr
TERMUX_HOME=/data/data/com.termux/files/home
# proot-distro cambio de layout: las versiones nuevas usan containers/<d>/rootfs
# y las viejas installed-rootfs/<d>. Aceptar ambos, o una actualizacion del
# paquete deja el router degradando a Termux plano sin aviso.
UBUNTU_ROOT=""
for _c in "$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs" \
          "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu"; do
  [ -d "$_c" ] && { UBUNTU_ROOT="$_c"; break; }
done
UPATH=/root/.hermes/node/bin:/root/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

printf '%s cmd=[%s]\n' "$(date +%H:%M:%S)" "$SSH_ORIGINAL_COMMAND" >>"$TERMUX_HOME/.ssh/router.log" 2>/dev/null

case "$SSH_ORIGINAL_COMMAND" in
  __termux__*)
    exec bash -c "${SSH_ORIGINAL_COMMAND#__termux__}"
    ;;
  sftp | internal-sftp | *sftp-server*)
    exec "$PREFIX/libexec/sftp-server"
    ;;
esac

# Si falta proot o el rootfs, degradar a Termux plano en vez de dejar sin acceso.
if ! command -v proot-distro >/dev/null 2>&1 || [ -z "$UBUNTU_ROOT" ]; then
  if [ -z "$SSH_ORIGINAL_COMMAND" ]; then
    exec bash -l
  fi
  exec bash -c "$SSH_ORIGINAL_COMMAND"
fi

case "$SSH_ORIGINAL_COMMAND" in
  *--bridge*)
    # Relay puro, nativo. Instrumentado: captura bytes de entrada/salida y stderr
    # para diagnosticar el handshake RPC.
    exec bash -c 'cd "$HOME" 2>/dev/null
      tee -a "$HOME/.ssh/bridge.in" \
        | { eval "$1"; } 2>>"$HOME/.ssh/bridge.err" \
        | tee -a "$HOME/.ssh/bridge.out"' bash "$SSH_ORIGINAL_COMMAND"
    ;;
  *--serve*)
    # Los argumentos vienen entre comillas simples: partir por ' da tokens limpios.
    sock=$(printf '%s' "$SSH_ORIGINAL_COMMAND" | tr "'" '\n' | grep -m1 '\.sock$')
    srv=$(printf '%s' "$SSH_ORIGINAL_COMMAND" | tr "'" '\n' | grep -m1 '/server$')
    tok=$(printf '%s' "$SSH_ORIGINAL_COMMAND" | tr "'" '\n' | grep -m1 '/token\.')
    out="$TERMUX_HOME/.ssh/serve.out"
    err="$TERMUX_HOME/.ssh/serve.err"
    : >"$out"
    : >"$err"

    setsid nohup proot-distro login ubuntu --no-kill-on-exit -- \
      env INSIDE_PROOT=1 HOME="$TERMUX_HOME" PATH="$UPATH" \
      bash -c 'cd "$HOME" 2>/dev/null; eval "$1"' bash "$SSH_ORIGINAL_COMMAND" \
      >"$out" 2>"$err" </dev/null &

    # No alcanza con que exista el archivo de socket: --stop deja el viejo en disco.
    # Tampoco alcanza con que el socket responda: hasta que el --stop se concrete,
    # quien responde es el daemon VIEJO. La senal precisa es el token-file, que el
    # daemon nuevo borra al leerlo durante su arranque.
    if [ -n "$sock" ] && [ -n "$srv" ] && [ -x "$srv" ]; then
      i=0
      while [ "$i" -lt 60 ]; do
        if { [ -z "$tok" ] || [ ! -e "$tok" ]; } && [ -S "$sock" ] &&
           timeout 3 "$srv" --bridge --socket "$sock" </dev/null >/dev/null 2>&1; then
          break
        fi
        sleep 1
        i=$((i + 1))
      done
    elif [ -n "$sock" ]; then
      i=0
      while [ "$i" -lt 40 ]; do
        [ -S "$sock" ] && break
        sleep 1
        i=$((i + 1))
      done
      sleep 2
    else
      sleep 5
    fi
    cat "$out" 2>/dev/null
    exit 0
    ;;
esac

# Arrancar en el home, como hace una sesion SSH normal. El comando se pasa como
# argumento posicional (no interpolado) para no romper el quoting.
if [ -z "$SSH_ORIGINAL_COMMAND" ]; then
  # Sin exec a proposito: al salir de Ubuntu se cae a una shell de Termux en vez
  # de cortar la sesion SSH. Asi siempre queda una via de escape.
  proot-distro login ubuntu -- \
    env INSIDE_PROOT=1 HOME="$TERMUX_HOME" PATH="$UPATH" \
    bash -c 'cd "$HOME" 2>/dev/null; exec bash'
  printf '\n  Saliste de Ubuntu, estas en Termux.\n  Volver: ubuntu   .   Cerrar: exit\n\n'
  exec env TERMUX_PLANO=1 bash
fi

exec proot-distro login ubuntu -- \
  env INSIDE_PROOT=1 HOME="$TERMUX_HOME" PATH="$UPATH" \
  bash -c 'cd "$HOME" 2>/dev/null; eval "$1"' bash "$SSH_ORIGINAL_COMMAND"
