#!/data/data/com.termux/files/usr/bin/sh
# Va en ~/.termux/boot/ y requiere la app Termux:Boot instalada (misma fuente
# que Termux: F-Droid con F-Droid, GitHub con GitHub). Abrirla una vez a mano.
termux-wake-lock
export SVDIR=$PREFIX/var/service
export LOGDIR=$PREFIX/var/log
(service-daemon start >/dev/null 2>&1 &)
