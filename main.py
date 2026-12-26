import ctypes
import os
import sys
import threading
import time

# Eco arranca con pythonw.exe (sin consola) para no dejar ninguna ventana en
# la barra de tareas. Sin consola, sys.stdout/err pueden ser None y entonces
# cualquier print() del programa fallaría — se redirigen a la "nada" ANTES de
# importar nada que pudiera imprimir al cargarse.
if sys.stdout is None or sys.stderr is None:
    try:
        _nul = open(os.devnull, "w", encoding="utf-8")
        if sys.stdout is None:
            sys.stdout = _nul
        if sys.stderr is None:
            sys.stderr = _nul
    except Exception:
        pass

from core.assistant import Eco
from interface.window import EcoWindow
from interface.tray_icon import TrayIcon


# Se guarda el "mutex" mientras el proceso viva: es lo que marca "ya hay un
# Eco corriendo". Windows lo libera solo al cerrarse el proceso.
_MUTEX = None


def _ya_hay_otra_instancia():
    """
    Evita que corran DOS Ecos a la vez (los dos escuchando el micrófono,
    dos caritas, dos íconos de bandeja). Pasa fácil con el inicio
    automático: si ya hay uno corriendo oculto y abres otro a mano, o si
    quedan dos mecanismos de arranque. Si no se puede comprobar, se deja
    arrancar (mejor dos Ecos que ninguno).
    """
    global _MUTEX
    try:
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel32.CreateMutexW.restype = ctypes.c_void_p
        kernel32.CreateMutexW.argtypes = [
            ctypes.c_void_p, ctypes.c_int, ctypes.c_wchar_p
        ]
        _MUTEX = kernel32.CreateMutexW(
            None, False, "Local\\EcoAsistenteUnaSolaInstancia"
        )
        # 183 = ya existe. 5 = acceso denegado: pasa cuando el Eco que ya
        # corre es de administrador y esta copia no; también es "ya hay uno".
        return ctypes.get_last_error() in (183, 5)
    except Exception:
        return False


def _salir():
    # os._exit en vez de sys.exit: hay varios hilos en segundo plano
    # (voz, Eco, la ventana) que no van a terminar solos a tiempo
    # con un cierre "educado" — esto corta todo de una.
    os._exit(0)


def main():

    if _ya_hay_otra_instancia():
        print(
            "Eco ya está corriendo (búscala en el ícono de la bandeja del "
            "sistema, junto al reloj). Esta segunda copia se cierra."
        )
        time.sleep(5)
        return

    window = EcoWindow()

    eco = Eco()
    eco.set_interface(window)

    # Lo que escribas en la ventana se procesa exactamente igual
    # que un comando por voz o por consola (mismo respond()).
    window.set_on_submit(eco.respond)

    # Eco (consola + hilo de voz) corre en su propio hilo,
    # porque Tkinter (la ventana) solo puede correr su mainloop
    # en el hilo principal.
    eco_thread = threading.Thread(
        target=eco.start,
        daemon=True
    )
    eco_thread.start()

    # =====================================================
    # ÍCONO DE BANDEJA
    # Eco corre con pythonw.exe (sin consola), así que no hay ninguna
    # ventana en la barra de tareas que ocultar: la carita se maneja
    # sola y aquí solo queda un ícono junto al reloj con la opción de
    # cerrar Eco del todo. Si faltan pystray/Pillow, Eco igual funciona
    # por voz, solo sin ese ícono.
    # =====================================================

    tray = TrayIcon(on_exit=_salir)

    if tray.disponible():
        tray_thread = threading.Thread(
            target=tray.run,
            daemon=True
        )
        tray_thread.start()

    window.ready()
    window.run()


if __name__ == "__main__":
    main()