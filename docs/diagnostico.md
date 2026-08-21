# Diagnóstico

## Por mensaje de error

| Error | Causa | Arreglo |
|---|---|---|
| `Host denied (verification failed)` | La huella no está en el `known_hosts` **del lado que conecta**. Claude Desktop en Windows usa `C:\Users\<user>\.ssh\known_hosts`, no el de WSL | `ssh-keyscan -p 8022 <ip> >> <known_hosts>` |
| `All configured authentication methods failed` | El cliente no puede usar la clave y cae a contraseña: ruta inexistente para ese SO, o permisos abiertos — Windows rechaza claves accesibles por otros usuarios | `icacls <clave> /inheritance:r /grant:r <usuario>:F`. Confirmar en el log del sshd si aparece `Failed password` en vez de `Accepted publickey` |
| `Couldn't install the Claude CLI on the remote (cli archive)` | Detectó plataforma Android y no hay binario publicado | Rutear los comandos a Ubuntu: ahí `uname -sm` da `Linux aarch64` con glibc |
| `Couldn't open an SFTP session` | El `ForceCommand` secuestra también el subsistema SFTP | Ramificar por `*sftp-server*` al `sftp-server` nativo |
| `RPC transport closed during capability handshake` | Dos causas posibles, ver abajo | |
| Los comandos caen en Termux pese al `ForceCommand` | `proot-distro` cambió de layout: usa `containers/<d>/rootfs` en vez de `installed-rootfs/<d>`. Una ruta hardcodeada hace que el router degrade a su fallback **sin avisar** | Detectar ambas rutas. Un `pkg install proot-distro` sobre una instalación vieja dispara la migración |

## El handshake RPC

Desktop ejecuta `server --stop --socket X && server --serve --socket X --token-file Y`,
y unos segundos después `server --bridge --socket X`.

**1. El daemon muere.** proot usa `--kill-on-exit`, así que al terminar la sesión SSH que
lanzó `--serve` se lleva el daemon. Síntoma: `timeout waiting for daemon to accept`.
Arreglo: lanzarlo con `setsid nohup proot-distro login ubuntu --no-kill-on-exit -- ...`,
desacoplado de la sesión.

**2. El bridge llega antes que el daemon.** `--stop` deja el socket viejo en disco, así que
esperar a que el *archivo* exista termina al instante. Y probar la conexión tampoco basta:
hasta que `--stop` se concrete, quien responde es el daemon **viejo**. Síntoma:
`dial unix ...rpc.sock: connect: connection refused`. Arreglo: esperar a que **desaparezca
el token-file** (el daemon nuevo lo borra al leerlo) **y** que el socket acepte conexiones.
Verificación: el PID del daemon debe cambiar y `--serve` debe tardar segundos, no ms.

## Trampas operativas

- **La IP cambia** con DHCP. Cada cambio rompe los clientes: hay que reeditar el host y
  aceptar la huella nueva. La reserva DHCP en el router lo corta de raíz.
- **Android duerme el wifi**: latencias de 14 a 250 ms y cortes. `termux-wake-lock` más
  "sin restricciones" de batería. Ojo, `termux-wake-lock` no deja proceso: no se verifica
  con `ps`.
- **Reinstalar `openssh` estando conectado por SSH** reinicia el demonio y corta la sesión.
- **`(service-daemon start &)` desde una sesión SSH muere con ella** y se lleva el
  supervisor de runit. Usar `setsid nohup`.
- **`exec` en `.bashrc` no deja salida**: al salir de Ubuntu termina toda la sesión, porque
  no queda shell debajo. La sesión **Failsafe** de Termux (mantener presionado "NEW SESSION")
  ignora los scripts de arranque.
- **Android bloquea `/proc/net` y netlink** para apps sin root: `ifconfig` e `ip addr` no
  sirven para saber la IP. Sí funciona `curl -w '%{local_ip}'`.
