# termux-claude-code

Instala **Claude Code** en Android usando **Termux**, con SSH listo para entrar desde
otra máquina (Termius, `ssh`, o la conexión remota de Claude Desktop).

## Instalación

```bash
curl -fsSL https://raw.githubusercontent.com/lanixus/termux-claude-code/main/install.sh | bash
```

Es interactivo: pregunta la contraseña que quieras para SSH, acepta una clave pública
opcional, y consulta si instalar Ubuntu + Claude Code. Se puede volver a correr sin
romper nada.

## Por qué hace falta Ubuntu

Claude Code **no corre nativo en Termux**. El paquete npm solo publica binarios para
`darwin-arm64/x64`, `linux-x64`, `linux-arm64`, `linux-*-musl` y `win32-*`. Termux es
aarch64 pero usa **Bionic**, la libc de Android, que no es glibc ni musl.

Su `install.cjs` incluso contempla `linux-arm64-android`, pero ese paquete **no está
publicado**: el postinstall avisa `Native binaries for linux-arm64-android are not
available on this release channel`.

La salida es un rootfs Ubuntu con `proot-distro`, que sí tiene glibc real.

## Qué deja configurado

- `sshd` en el puerto **8022**, supervisado por `termux-services` (arranca solo al abrir Termux)
- `termux-wake-lock` enganchado al arranque del sshd, para que Android no congele el CPU
  con la pantalla apagada y corte las sesiones
- Keepalives SSH que toleran los baches del wifi al dormirse
- Ubuntu con Node.js (NodeSource) y Claude Code
- Un **router de sesiones SSH** que manda cada canal a donde corresponde
- Banner de inicio con RAM, disco, CPU, IP local y los datos de conexión SSH
- Script de arranque tras reinicio en `~/.termux/boot/`

## El router de sesiones

| Canal | Dónde corre | Por qué |
|---|---|---|
| SFTP | Termux nativo | El `sftp-server` de Ubuntu muere bajo proot: llama `prctl(PR_SET_DUMPABLE)`, proot no lo emula y OpenSSH aborta con `unable to make the process undumpable` |
| `server --bridge` | Termux nativo | Es solo un relay stdio↔socket y el binario es Go estático |
| `server --serve` | Ubuntu, desacoplado | proot corre con `--kill-on-exit` y mataría al daemon al terminar la sesión SSH |
| Resto | Ubuntu (proot) | Ahí hay glibc: el CLI corre y el instalador detecta `linux-arm64` |

Las rutas coinciden entre canales porque el home de Termux es visible dentro del proot
en la **misma ruta absoluta**, y las sesiones de Ubuntu usan `HOME` apuntando ahí.

Escape hatch: el prefijo `__termux__` ejecuta en Termux plano.

```bash
ssh -p 8022 usuario@ip '__termux__sv status $PREFIX/var/service/sshd'
```

## Diagnóstico

| Error | Causa | Arreglo |
|---|---|---|
| `Host denied (verification failed)` | La huella no está en el `known_hosts` **del lado que conecta** (Claude Desktop en Windows usa `C:\Users\<user>\.ssh\known_hosts`) | `ssh-keyscan -p 8022 <ip> >> <known_hosts>` |
| `All configured authentication methods failed` | El cliente no puede usar la clave y cae a contraseña: ruta inexistente para ese SO, o permisos abiertos —Windows rechaza claves accesibles por otros usuarios | `icacls <clave> /inheritance:r /grant:r <usuario>:F` |
| `Couldn't install the Claude CLI on the remote (cli archive)` | Detectó Android y no hay binario publicado | Rutear los comandos a Ubuntu |
| `Couldn't open an SFTP session` | El `ForceCommand` secuestra el subsistema SFTP | Ramificar por `*sftp-server*` al `sftp-server` nativo |
| `RPC transport closed during capability handshake` | El daemon murió con la sesión, o el bridge llegó antes de que estuviera escuchando | Lanzar `--serve` desacoplado y esperar a que **desaparezca el token-file** y el socket acepte |
| Comandos caen en Termux en vez de Ubuntu | proot-distro cambió de layout (`containers/` en vez de `installed-rootfs/`) y el router degradó a su fallback | Ya contemplado: acepta ambos layouts |

## Pasos manuales que quedan

1. **Termux:Boot** (F-Droid, misma fuente que Termux) para que el SSH arranque tras
   reiniciar el dispositivo sin abrir la app. Hay que abrirla una vez.
2. **Reserva DHCP** en el router. La IP cambia seguido y cada cambio obliga a reeditar
   el host en Desktop/Termius y a aceptar la huella de nuevo.

## Limitaciones

- Claude Desktop **no soporta Termux oficialmente** (solo Linux glibc y macOS). Esto
  funciona rodeando su instalador, no con soporte del producto.
- Dentro de proot se es `root`, y Claude Code deshabilita Bypass Permissions como root.
