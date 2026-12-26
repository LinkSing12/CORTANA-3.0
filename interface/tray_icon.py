"""
ECO - Ícono de bandeja del sistema.

Eco corre sin consola (con pythonw.exe) para no dejar ninguna ventana
en la barra de tareas. Este ícono en la bandeja (la flechita de "iconos
ocultos" junto al reloj) es la forma limpia de cerrar Eco del todo sin
tener que buscarla en el Administrador de tareas.

Requiere: pip install pystray Pillow

Si falta cualquiera de los dos paquetes, Eco sigue funcionando
igual (voz + carita), solo sin el ícono de bandeja.
"""

try:
    import pystray
    from PIL import Image, ImageDraw
except ImportError:
    pystray = None


def _icono_imagen():
    """
    Dibuja un ícono simple (círculo cian sobre fondo oscuro) a mano,
    para no depender de ningún archivo .ico externo que haya que
    distribuir aparte.
    """
    size = 64
    imagen = Image.new("RGBA", (size, size), (11, 15, 20, 255))
    dibujo = ImageDraw.Draw(imagen)
    dibujo.ellipse((10, 10, size - 10, size - 10), fill=(0, 217, 255, 255))
    return imagen


class TrayIcon:

    def __init__(self, on_exit=None):
        """
        on_exit: función sin argumentos, llamada antes de cerrar todo.
        """
        self._on_exit = on_exit
        self._icon = None

    def disponible(self):
        return pystray is not None

    def _salir(self, icon, item):
        if self._on_exit:
            try:
                self._on_exit()
            except Exception:
                pass
        icon.stop()

    def run(self):
        """
        Bloquea este hilo mientras el ícono esté activo — por eso
        main.py lo corre en su propio hilo, no en el principal (el
        principal lo necesita la ventana de la carita).
        """
        if not self.disponible():
            print(
                "ℹ️ Falta 'pystray' y/o 'Pillow' (pip install pystray "
                "Pillow) — Eco sigue funcionando, solo sin ícono "
                "en la bandeja del sistema."
            )
            return

        menu = pystray.Menu(
            pystray.MenuItem("Salir", self._salir),
        )

        self._icon = pystray.Icon("eco", _icono_imagen(), "Eco", menu)
        self._icon.run()

    def detener(self):
        if self._icon:
            try:
                self._icon.stop()
            except Exception:
                pass
