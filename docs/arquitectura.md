# Arquitectura

## Por qué hace falta Ubuntu

Claude Code **no corre nativo en Termux**. El paquete npm solo publica binarios para
`darwin-arm64/x64`, `linux-x64`, `linux-arm64`, `linux-*-musl` y `win32-*`. Termux es
aarch64 pero usa **Bionic**, la libc de Android, que no es glibc ni musl.

Su `install.cjs` incluso contempla `linux-arm64-android`, pero ese paquete **no está
publicado**: el postinstall avisa `Native binaries for linux-arm64-android are not
available on this release channel`.

La salida es un rootfs Ubuntu con `proot-distro`, que sí tiene glibc real.

## El router de sesiones SSH

Un `ForceCommand` en sshd manda cada canal a donde funciona:

| Canal | Dónde corre | Por qué |
|---|---|---|
| SFTP | Termux nativo | El `sftp-server` de Ubuntu muere bajo proot: llama `prctl(PR_SET_DUMPABLE)`, proot no lo emula y OpenSSH aborta con `unable to make the process undumpable` |
| `server --bridge` | Termux nativo | Es solo un relay stdio↔socket y el binario es Go estático |
| `server --serve` | Ubuntu, desacoplado | proot corre con `--kill-on-exit` y mataría al daemon al terminar la sesión SSH |
| Resto | Ubuntu (proot) | Ahí hay glibc: el CLI corre y el instalador detecta `linux-arm64` |

Las rutas coinciden entre canales porque el home de Termux es visible dentro del proot
en la **misma ruta absoluta**, y las sesiones de Ubuntu usan `HOME` apuntando ahí. Por eso
lo que sube por SFTP es exactamente lo que ve el `claude` que corre en Ubuntu.

## Escape hatch

El prefijo `__termux__` ejecuta en Termux plano, salteando el proot:

```bash
ssh -p 8022 usuario@ip '__termux__sv status $PREFIX/var/service/sshd'
```

Es imprescindible para mantenimiento: sin él, un router roto deja sin acceso por todos
los canales. Si eso pasa, en el dispositivo:

```bash
cp /data/data/com.termux/files/home/.ssh/force-router.{bak,sh}
```

## Limitaciones

- Claude Desktop **no soporta Termux oficialmente** (solo Linux glibc y macOS). Esto
  funciona rodeando su instalador, no con soporte del producto.
- Dentro de proot se es `root`, y Claude Code deshabilita Bypass Permissions como root.
