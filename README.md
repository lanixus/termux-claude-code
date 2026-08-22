# termux-claude-code

Claude Code corriendo en Android, con SSH listo para entrar desde otra máquina.

## Instalación

```bash
curl -fsSL https://raw.githubusercontent.com/lanixus/termux-claude-code/main/install.sh | bash
```

Interactivo: pide la contraseña que quieras para SSH, acepta una clave pública opcional
y consulta si instalar Ubuntu.

**Si ya hay una instalación**, detecta el estado y ofrece un menú en vez de reinstalar:

```
==> Ya hay una instalación
    Ubuntu: instalado   ·   Al abrir Termux: entra a Ubuntu

    1) Dejar todo como está
    2) Actualizar   (reinstala scripts y reaplica la configuración)
    3) Cambiar configuración
```

Desde "Cambiar configuración" podés alternar si al abrir Termux entrás a Ubuntu o te
quedás en Termux, si las sesiones SSH van a Ubuntu o a Termux plano, y cambiar la
contraseña o agregar una clave pública.

## Qué deja andando

- SSH en el puerto **8022**, supervisado: arranca solo al abrir Termux
- Claude Code dentro de un Ubuntu con glibc — en Termux no corre, ver [arquitectura](docs/arquitectura.md)
- Banner de inicio con RAM, disco, CPU, IP local y los datos de conexión
- Wake-lock y keepalives para que Android no corte las sesiones

## Uso

| Quiero | Hago |
|---|---|
| Usar Claude Code | Abro Termux (entra solo a Ubuntu) y escribo `claude` |
| Entrar desde otra máquina | `ssh -p 8022 usuario@ip` — los datos los muestra el banner |
| Salir de Ubuntu sin cerrar la sesión | `exit` — caés en Termux, la sesión sigue viva |
| Volver a entrar a Ubuntu | `ubuntu` |
| No entrar a Ubuntu al abrir Termux | `TERMUX_PLANO=1 bash` |
| Correr algo en Termux por SSH | Prefijo `__termux__` en el comando |

## Pendientes manuales

1. **Termux:Boot** (F-Droid, misma fuente que Termux) para que el SSH arranque tras
   reiniciar sin abrir la app. Hay que abrirla una vez.
2. **Reserva DHCP** en el router: la IP cambia seguido y cada cambio obliga a reeditarla
   en los clientes.

## Documentación

- [Flujo](docs/flujo.md) — qué pasa en cada momento, de la instalación al reinicio
- [Arquitectura](docs/arquitectura.md) — por qué hace falta Ubuntu y cómo se rutea cada canal SSH
- [Diagnóstico](docs/diagnostico.md) — tabla de errores, causas y arreglos
