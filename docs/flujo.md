# Flujo

## Al abrir Termux en el dispositivo

```
Abrís Termux
   ├─ arrancan los servicios (sshd sube solo)
   ├─ se imprime el banner: RAM, disco, CPU, IP y datos de conexión
   └─ exec → entrás en Ubuntu, con `claude` disponible
```

Para volver a Termux plano (por ejemplo para `pkg` o `sv`): `TERMUX_PLANO=1 bash`

## Al conectarte desde otra máquina

Los datos de conexión los muestra el propio banner. Entrás por `ssh` o Termius y caés
directo en Ubuntu, con `~` apuntando al home de Termux.

## Cuando conecta Claude Desktop

Desktop abre **varios canales SSH** y el router manda cada uno a donde funciona:

```
Desktop conecta
   │
   ├─ SFTP ──────────────► Termux nativo       sube el CLI y el server
   │
   ├─ sondas + --install ─► Ubuntu (proot)      ve glibc → baja linux-arm64
   │
   ├─ --serve ───────────► Ubuntu, DESACOPLADO  el daemon sobrevive a que
   │                                            termine la sesión SSH
   │                       ⤷ el router espera a que desaparezca el
   │                         token-file y el socket acepte conexiones
   │
   └─ --bridge ──────────► Termux nativo        relay puro hacia el daemon
```

El porqué de cada destino está en [arquitectura.md](arquitectura.md).

## Después de reiniciar el dispositivo

```
Reinicio
   ├─ con Termux:Boot instalado  → arranca todo solo
   └─ sin Termux:Boot            → abrís Termux una vez y queda listo
```

Si la IP cambió hay que actualizarla en Desktop o Termius **y** aceptar la huella nueva
del host. Una reserva DHCP en el router elimina este paso.
