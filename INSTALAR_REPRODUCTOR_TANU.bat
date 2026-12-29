@echo off
:: =====================================================================
::  TANU REPRODUCTOR DE VIDEO - instalador
::  Doble clic: instala el reproductor y crea el acceso directo.
::  Si ya esta instalado, ofrece actualizarlo o quitarlo.
::  Todo queda en %LOCALAPPDATA%\ReproductorTanu y no necesita administrador.
::  El programa en Python viene mas abajo, en este mismo archivo.
:: =====================================================================
setlocal
title Tanu reproductor de Video
set "TANU_BAT=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText($env:TANU_BAT); $i=$s.IndexOf('#'+'PSSTART'); $j=$s.IndexOf('#'+'PSEND'); iex $s.Substring($i,$j-$i)"
exit /b

#PSSTART
$ErrorActionPreference = 'Continue'
$BASE    = Join-Path $env:LOCALAPPDATA 'ReproductorTanu'
$ENTORNO = Join-Path $BASE 'env'
$MOTOR   = Join-Path $BASE 'mpv'
$PY      = Join-Path $ENTORNO 'Scripts\python.exe'
$PYW     = Join-Path $ENTORNO 'Scripts\pythonw.exe'
$APP     = Join-Path $BASE 'reproductor_tanu.py'
$REGISTRO = Join-Path $BASE 'instalacion.txt'
$LNK     = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Tanu reproductor de Video.lnk'
$MPV     = 'mpv-dev-x86_64-20261108-git-55d3feb45c'
$MPV_SHA = '7c147cb7ceaba717414e782ef4398de728f679db6e86daaa8aeb175670cb7994'
$PAQUETES = @('PySide6-Essentials==6.12.1', 'mpv==1.0.8',
    'winrt-runtime==4.2.1', 'winrt-Windows.Foundation==4!10.0.28000.3231', 'winrt-Windows.Foundation.Collections==4!10.0.28000.3231',
    'winrt-Windows.Storage==4!10.0.28000.3231', 'winrt-Windows.Storage.Streams==4!10.0.28000.3231',
    'winrt-Windows.ApplicationModel.DataTransfer==4!10.0.28000.3231', 'winrt-Windows.ApplicationModel.DataTransfer.Interop==4.0.0')

function Ok($t)    { Write-Host ('  ' + $t) -ForegroundColor Green }
function Aviso($t) { Write-Host ('  ' + $t) -ForegroundColor Yellow }
function Pausa     { Write-Host ''; [void](Read-Host '  Presiona Enter para cerrar') }

function Buscar-Uv {
    $m = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $u = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$m;$u;$env:LOCALAPPDATA\Microsoft\WinGet\Links;$env:USERPROFILE\.local\bin"
    $c = Get-Command uv -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { $c.Source }
}

function Esperar-Cierre {
    while (Get-Process -Name pythonw, python -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($BASE + '\', 'OrdinalIgnoreCase') }) {
        Aviso 'El reproductor esta abierto.'
        [void](Read-Host '  Cierralo y presiona Enter')
    }
}

function Extraer-App {
    $s = [IO.File]::ReadAllText($env:TANU_BAT)
    $ini = '#' + 'PYSTART'; $fin = '#' + 'PYEND'
    $i = $s.IndexOf($ini); $j = $s.IndexOf($fin)
    if ($i -lt 0 -or $j -lt 0) { throw 'El archivo esta incompleto. Vuelve a copiar el codigo entero.' }
    $py = $s.Substring($i + $ini.Length, $j - $i - $ini.Length).Trim() + "`r`n"
    [IO.File]::WriteAllText($APP, $py, (New-Object System.Text.UTF8Encoding($false)))
}

function Bajar($url, $destino, $sha) {
    # curl viene con Windows 10 y 11, y SourceForge le entrega el archivo directo
    & curl.exe -L --fail --retry 3 --connect-timeout 20 '-#' -o $destino $url
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $destino)) { return $false }
    if ($sha -and (Get-FileHash -LiteralPath $destino -Algorithm SHA256).Hash -ne $sha) { return $false }
    return $true
}

function Poner-Motor {
    # libmpv es el motor de mpv. Queda en la carpeta del reproductor y no toca el mpv que ya tengas.
    $dll = Join-Path $MOTOR 'libmpv-2.dll'
    $marca = Join-Path $MOTOR 'version.txt'
    if ((Test-Path -LiteralPath $dll) -and (Test-Path -LiteralPath $marca) -and ([IO.File]::ReadAllText($marca).Trim() -eq $MPV)) { return }
    $tmp = Join-Path $env:TEMP ('tanu_mpv_' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $tmp, $MOTOR | Out-Null
    try {
        $paquete = Join-Path $tmp 'mpv.7z'
        $abridor = Join-Path $tmp '7zr.exe'
        if (-not (Bajar 'https://github.com/ip7z/7zip/releases/download/26.00/7zr.exe' $abridor '4bec0bc59836a890a11568b58bd12a3e7b23a683557340562da211b6088058ba')) {
            throw 'No se pudo bajar el descompresor. Revisa la conexion a internet.'
        }
        if (-not (Bajar "https://downloads.sourceforge.net/project/mpv-player-windows/libmpv/$MPV.7z" $paquete $MPV_SHA)) {
            Aviso 'SourceForge no respondio bien. Probando con GitHub...'
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $r = Invoke-RestMethod -UseBasicParsing -Uri 'https://api.github.com/repos/shinchiro/mpv-winbuild-cmake/releases/latest'
            $a = $r.assets | Where-Object { $_.name -match '^mpv-dev-x86_64-\d{8}-git-[0-9a-f]+\.7z$' } | Select-Object -First 1
            if (-not $a -or -not (Bajar $a.browser_download_url $paquete '')) { throw 'No se pudo bajar el motor de video. Vuelve a intentarlo en un rato.' }
        }
        & $abridor e $paquete "-o$tmp" 'libmpv-2.dll' -y | Out-Null
        $nueva = Join-Path $tmp 'libmpv-2.dll'
        if (-not (Test-Path -LiteralPath $nueva)) { throw 'El motor de video llego incompleto. Vuelve a intentarlo.' }
        Move-Item -LiteralPath $nueva -Destination $dll -Force -ErrorAction Stop
        [IO.File]::WriteAllText($marca, $MPV)
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Instalar {
    Esperar-Cierre
    Write-Host '  [1/5] Buscando uv (el que instala Python y sus piezas)...'
    $uv = Buscar-Uv
    if (-not $uv) {
        if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
            Start-Process 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1'
            throw 'No se encontro winget. Instala "Instalador de aplicacion" desde Microsoft Store y vuelve a abrir este archivo.'
        }
        winget install -e --id astral-sh.uv --accept-package-agreements --accept-source-agreements | Out-Host
        $uv = Buscar-Uv
        if (-not $uv) { throw 'No se pudo instalar uv. Cierra esta ventana y vuelve a abrir este archivo.' }
    }

    Write-Host ''
    Write-Host '  [2/5] Preparando Python solo para el reproductor (la primera vez baja unos 100 MB)...'
    New-Item -ItemType Directory -Force -Path $BASE | Out-Null
    if (Test-Path -LiteralPath $PY) {
        & $PY -c 'pass'
        if ($LASTEXITCODE -ne 0) { Remove-Item -LiteralPath $ENTORNO -Recurse -Force -ErrorAction SilentlyContinue }
    }
    if (-not (Test-Path -LiteralPath $PY)) {
        & $uv venv $ENTORNO --python 3.13 --managed-python | Out-Host
        if (-not (Test-Path -LiteralPath $PY)) { throw 'No se pudo preparar Python. Revisa la conexion a internet y vuelve a intentarlo.' }
    }
    & $uv pip install --python $PY $PAQUETES | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'No se pudieron bajar las piezas del reproductor. Revisa la conexion a internet y vuelve a intentarlo.' }

    Write-Host ''
    Write-Host '  [3/5] Poniendo el motor de video mpv (la primera vez baja unos 32 MB)...'
    Poner-Motor

    Write-Host ''
    Write-Host '  [4/5] Copiando el reproductor y probando que abra...'
    Extraer-App
    & $PY $APP --probar | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'El reproductor no paso la prueba. Mandame una captura de esta ventana.' }

    Write-Host ''
    Write-Host '  [5/5] Agregandolo a "Abrir con" y creando el acceso directo...'
    & $PY $APP --registrar | Out-Host
    if ($LASTEXITCODE -ne 0) { Aviso 'El reproductor quedo instalado, pero no se pudo agregar a "Abrir con".' }
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($LNK)
    $s.TargetPath = $PYW
    $s.Arguments = '"' + $APP + '"'
    $s.WorkingDirectory = $BASE
    $ico = Join-Path $BASE 'reproductor.ico'
    if (Test-Path -LiteralPath $ico) { $s.IconLocation = $ico }
    $s.Save()

    Write-Host ''
    Ok 'LISTO. Quedo en el Escritorio como "Tanu reproductor de Video".'
    Write-Host ''
    Write-Host '  Para que tus videos se abran siempre con el:'
    Write-Host '   1. Clic derecho en un .MKV > Abrir con > Elegir otra aplicacion'
    Write-Host '   2. Elige "Tanu reproductor de Video" y marca "Siempre"'
    Write-Host '   3. Repite con un .MP4 y un .MOV'
    Start-Process -FilePath $PYW -ArgumentList ('"' + $APP + '"')
}

function Quitar {
    Esperar-Cierre
    if (Test-Path -LiteralPath $PY) { & $PY $APP --quitar | Out-Host }
    Remove-Item -LiteralPath $LNK -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $BASE -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $BASE) { Aviso 'Quedaron archivos en uso. Cierra el reproductor y vuelve a intentarlo.' }
    else { Ok 'Reproductor quitado. Tus videos, capturas y favoritas.txt siguen donde estaban.' }
}

Write-Host ''
Write-Host '  TANU REPRODUCTOR DE VIDEO' -ForegroundColor Cyan
Write-Host ''
$anota = $false
try {
    $op = '1'
    if (Test-Path -LiteralPath $BASE) {
        Write-Host '     [1] Actualizar o reparar el reproductor [por defecto]'
        Write-Host '     [2] Quitarlo de este PC'
        Write-Host '     [0] Salir'
        $op = (Read-Host '  Elige').Trim()
        Write-Host ''
        if ($op -eq '0') { return }
    }
    if ($op -eq '2') { Quitar } else {
        New-Item -ItemType Directory -Force -Path $BASE | Out-Null
        try { Start-Transcript -LiteralPath $REGISTRO -Force | Out-Null; $anota = $true } catch { }
        Instalar
    }
} catch {
    Write-Host ''
    Write-Host ('  ERROR: ' + $_.Exception.Message) -ForegroundColor Red
    if ($anota) { Write-Host ('  El detalle quedo en ' + $REGISTRO) }
} finally {
    if ($anota) { try { Stop-Transcript | Out-Null } catch { } }
}
Pausa
#PSEND

#PYSTART
# Tanu reproductor de Video
# Misma forma de usarse que el visor de fotos, con mpv por dentro (libmpv).
# Los likes quedan en favoritas.txt dentro de cada carpeta, el mismo archivo del visor.
# Nunca modifica los videos.
#
# Uso:  reproductor_tanu.py [video o carpeta]
#       reproductor_tanu.py --registrar | --quitar | --probar   (lo usa el instalador)

import base64
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import traceback
import urllib.request
import zlib
from collections import OrderedDict

from PySide6.QtCore import (QAbstractListModel, QByteArray, QEvent, QFile, QFileSystemWatcher, QModelIndex,
                            QObject, QPoint, QRect, QRectF, QRunnable, QSettings, QSize, QStandardPaths, Qt,
                            QThread, QThreadPool, QTimer, QUrl, Signal)
from PySide6.QtGui import (QColor, QCursor, QDesktopServices, QFontDatabase, QIcon, QImage, QKeySequence,
                           QPainter, QPixmap, QShortcut, QTransform)
from PySide6.QtNetwork import QLocalServer, QLocalSocket
from PySide6.QtOpenGLWidgets import QOpenGLWidget
from PySide6.QtSvg import QSvgRenderer
from PySide6.QtWidgets import (QApplication, QFileDialog, QFrame, QHBoxLayout, QLabel, QListView, QMainWindow,
                               QMenu, QMessageBox, QProgressDialog, QSlider, QStyle, QStyledItemDelegate,
                               QToolButton, QVBoxLayout, QWidget)

NOMBRE = 'Tanu reproductor de Video'
VERSION = 8             # subirla en cada entrega: con esto el programa sabe si hay una nueva
URL_NUEVA = 'https://raw.githubusercontent.com/Ganonzord/natus/main/reproductor_tanu.py'
ARCHIVO_LIKES = 'favoritas.txt'
AQUI = os.path.dirname(os.path.abspath(__file__))
POSICIONES = os.path.join(AQUI, 'posiciones.json')
CARPETA_CAPTURAS = 'Capturas de video'
VEL_ANIME = 1.2         # la que alterna la tecla E
IDIOMAS_AUDIO = 'jpn,ja,spa,es,eng,en'
IDIOMAS_SUBS = 'spa,es,es-419,es-ES,eng,en'

EXT_FOTO = {'.nef', '.nrw', '.dng', '.cr2', '.cr3', '.arw', '.raf', '.orf', '.rw2', '.heic', '.heif', '.jpg', '.jpeg',
            '.jfif', '.png', '.webp', '.bmp', '.gif', '.tif', '.tiff'}
EXT_VIDEO = {'.mp4', '.mov', '.mkv', '.avi', '.m4v', '.webm', '.ts', '.wmv', '.mpg', '.mpeg', '.m2ts', '.mts',
             '.flv', '.3gp', '.ogv'}
EXTS = EXT_FOTO | EXT_VIDEO     # para leer favoritas.txt igual que el visor
EXT_SUB = {'.ass', '.ssa', '.srt', '.vtt', '.sub', '.sup'}

FONDO, BARRA, BORDE = '#1c1c1c', '#2b2b2b', '#3d3d3d'
TEXTO, SUAVE, ROJO = '#f2f2f2', '#b4b4b4', '#ff4d6d'


def buscar_fuente():
    """{'light', 'regular', 'bold'} -> (familia, peso), o {} para dejar la fuente de Windows."""
    caras = {}
    for cual, datos in ROBOTO.items():
        n = QFontDatabase.addApplicationFontFromData(QByteArray(zlib.decompress(base64.b64decode(datos))))
        familias = QFontDatabase.applicationFontFamilies(n) if n >= 0 else []
        if not familias:
            return {}
        caras[cual] = (familias[0], {'light': 300, 'regular': 400, 'bold': 700}[cual])
    return caras


def css_fuente(cara):
    return 'font-family: "%s"; font-weight: %d;' % cara


def extension(ruta):
    return os.path.splitext(ruta)[1].lower()


def orden_natural(nombre):
    """DSC_9 antes que DSC_10, igual que el Explorador."""
    return [(0, int(p), '') if p.isdigit() else (1, 0, p.lower())
            for p in re.split(r'([0-9]+)', nombre) if p]


def corto(x, decimales=1):
    """2.80 -> 2,8   50.0 -> 50"""
    return (('%.' + str(decimales) + 'f') % x).rstrip('0').rstrip('.').replace('.', ',')


def abrir_con(ruta, ventana):
    """La ventana de Windows "Como quieres abrir este archivo?"."""
    import ctypes
    from ctypes import wintypes

    class Info(ctypes.Structure):
        _fields_ = [('archivo', wintypes.LPCWSTR), ('clase', wintypes.LPCWSTR), ('modo', ctypes.c_int)]

    def pedir():    # en otro hilo, para que el visor no se congele mientras eliges
        ole = ctypes.WinDLL('ole32')
        ole.CoInitializeEx(None, 2)
        try:
            f = ctypes.WinDLL('shell32').SHOpenWithDialog
            f.argtypes, f.restype = [wintypes.HWND, ctypes.POINTER(Info)], ctypes.c_long
            res = f(ventana, ctypes.byref(Info(ruta, None, 4))) & 0xffffffff    # 4 = abrir con lo elegido
            if res not in (0, 1, 0x800704C7):       # 0x800704C7 = cancelaste
                subprocess.Popen('rundll32.exe shell32.dll,OpenAs_RunDLL ' + ruta)
        finally:
            ole.CoUninitialize()

    threading.Thread(target=pedir, daemon=True).start()


def archivo_para_compartir(ruta):
    """Se llama en segundo plano: Windows no deja esperar en el hilo de la ventana."""
    from winrt.runtime import MTA, init_apartment
    from winrt.windows.storage import StorageFile
    try:
        init_apartment(MTA)
    except OSError:
        pass        # este hilo ya estaba preparado
    return StorageFile.get_file_from_path_async(ruta).get()


def compartir_windows(archivo, titulo, ventana):
    """El panel Compartir de Windows. Devuelve lo que hay que mantener vivo."""
    from winrt.windows.applicationmodel.datatransfer import interop
    gestor = interop.get_for_window(ventana)

    def entregar(_, pedido):
        datos = pedido.request.data
        datos.properties.title = titulo
        datos.set_storage_items([archivo])

    ficha = gestor.add_data_requested(entregar)
    interop.show_share_ui_for_window(ventana)
    return gestor, ficha, entregar


def clave(nombre):
    """Nombre sin extension conocida y sin importar mayusculas: une JPG y NEF."""
    base, ext = os.path.splitext(nombre.strip())
    return (base if ext.lower() in EXTS else nombre.strip()).lower()


class Likes:
    """favoritas.txt de una carpeta. Acepta tambien listas separadas por comas."""

    def __init__(self, carpeta):
        self.ruta = os.path.join(carpeta, ARCHIVO_LIKES)
        self.nombres = OrderedDict()
        self.leer()

    def leer(self):
        try:
            with open(self.ruta, 'rb') as f:
                datos = f.read()
        except FileNotFoundError:
            self.nombres = OrderedDict()
            return
        if datos[:2] in (b'\xff\xfe', b'\xfe\xff'):
            texto = datos.decode('utf-16', 'replace')
        else:
            try:
                texto = datos.decode('utf-8-sig')
            except UnicodeDecodeError:
                texto = datos.decode('cp1252', 'replace')
        nuevos = OrderedDict()
        for n in re.split(r'[\r\n,;]+', texto):
            n = n.strip().strip('"')
            if n:
                base, ext = os.path.splitext(n)
                nuevos.setdefault(clave(n), base if ext.lower() in EXTS else n)
        self.nombres = nuevos

    def tiene(self, ruta):
        return clave(os.path.basename(ruta)) in self.nombres

    def alternar(self, ruta):
        """Guarda al tiro. Devuelve True si quedo con like. Lanza OSError si no pudo."""
        self.leer()     # respeta lo que se haya editado a mano
        previos = OrderedDict(self.nombres)
        c = clave(os.path.basename(ruta))
        puesto = c not in self.nombres
        if puesto:
            self.nombres[c] = os.path.splitext(os.path.basename(ruta))[0]
        else:
            del self.nombres[c]
        temporal = self.ruta + '.tmp'
        try:
            with open(temporal, 'w', encoding='utf-8', newline='\r\n') as f:
                f.write(''.join(n + '\n' for n in self.nombres.values()))
            os.replace(temporal, self.ruta)
        except OSError:
            self.nombres = previos
            try:
                os.remove(temporal)
            except OSError:
                pass
            raise
        return puesto


class Copiador(QThread):
    avance = Signal(int, str)
    listo = Signal(int, int, list)      # copiadas, ya estaban, errores

    def __init__(self, rutas, destino, padre):
        super().__init__(padre)
        self.rutas, self.destino, self.cancelar = rutas, destino, False

    def run(self):
        copiadas, saltadas, errores = 0, 0, []
        for i, r in enumerate(self.rutas):
            if self.cancelar:
                break
            nombre = os.path.basename(r)
            self.avance.emit(i, nombre)
            final = os.path.join(self.destino, nombre)
            if os.path.exists(final):
                saltadas += 1
                continue
            parcial = final + '.parcial'
            try:
                shutil.copy2(r, parcial)
                os.rename(parcial, final)
                copiadas += 1
            except OSError as e:
                errores.append('%s: %s' % (nombre, e.strerror or e))
                try:
                    os.remove(parcial)
                except OSError:
                    pass
        self.listo.emit(copiadas, saltadas, errores)


def tiempo(s):
    s = max(0, int(s or 0))
    h, m, s = s // 3600, s // 60 % 60, s % 60
    return '%d:%02d:%02d' % (h, m, s) if h else '%d:%02d' % (m, s)


def por(v):
    return ('%.2f' % v).replace('.', ',') + 'x'


class Posiciones:
    """Donde quedaste en cada video. Guarda los ultimos 500."""

    def __init__(self, ruta=POSICIONES):
        self.ruta, self.d = ruta, {}
        try:
            with open(ruta, encoding='utf-8') as f:
                d = json.load(f)
            self.d = {k: v for k, v in d.items() if isinstance(v, list) and len(v) == 2
                      and all(isinstance(x, (int, float)) for x in v)}
        except (OSError, ValueError, AttributeError):
            pass

    def leer(self, ruta):
        """(segundo, duracion)"""
        return tuple(self.d.get(os.path.normcase(ruta), (0, 0)))

    def poner(self, ruta, pos, dur):
        k = os.path.normcase(ruta)
        self.d.pop(k, None)
        if pos > 10 and dur and dur - pos > min(60, dur * 0.05):      # si ya termino, parte de cero
            self.d[k] = [round(pos, 2), round(dur, 2)]
        while len(self.d) > 500:
            self.d.pop(next(iter(self.d)))

    def guardar(self):
        try:
            with open(self.ruta + '.tmp', 'w', encoding='utf-8') as f:
                json.dump(self.d, f, ensure_ascii=False)
            os.replace(self.ruta + '.tmp', self.ruta)
        except OSError:
            pass


def carpeta_fuente():
    """Deja Roboto en archivos, porque los subtitulos los dibuja mpv y no Qt."""
    carpeta = os.path.join(AQUI, 'fuentes')
    try:
        os.makedirs(carpeta, exist_ok=True)
        for cual, datos in ROBOTO.items():
            ruta, ttf = os.path.join(carpeta, 'Roboto-%s.ttf' % cual), zlib.decompress(base64.b64decode(datos))
            if not os.path.exists(ruta) or os.path.getsize(ruta) != len(ttf):
                with open(ruta, 'wb') as f:
                    f.write(ttf)
    except OSError:
        pass
    return carpeta


# ---------------------------------------------------------------- actualizaciones

def bajar_nueva():
    """(version, contenido) de lo que esta publicado."""
    try:
        with urllib.request.urlopen(urllib.request.Request(URL_NUEVA, headers={'User-Agent': 'Tanu'}), timeout=20) as resp:
            datos = resp.read()
    except OSError:
        raise OSError('No se pudo revisar si hay actualizaci\u00f3n. Revisa la conexi\u00f3n a internet.')
    m = re.search(rb'^VERSION = (\d+)', datos, re.M)
    if not m:
        raise OSError('Lo publicado no es el reproductor.')
    return int(m[1]), datos


def instalar_nueva(datos):
    """Prueba la version nueva aparte y solo si abre reemplaza la actual. Deja copia de la anterior."""
    yo = os.path.abspath(__file__)
    nueva = os.path.join(AQUI, 'reproductor_tanu.nuevo.py')
    with open(nueva, 'wb') as f:
        f.write(datos)
    try:
        if NOMBRE.encode() not in datos or b'def main(' not in datos:
            raise OSError('El archivo bajado no es el reproductor.')
        if subprocess.run([sys.executable, nueva, '--probar'], timeout=90).returncode != 0:
            raise OSError('La versi\u00f3n nueva no pas\u00f3 la prueba. Sigues con la de siempre.')
        shutil.copy2(yo, os.path.join(AQUI, 'reproductor_tanu.anterior.py'))
        os.replace(nueva, yo)
    except subprocess.TimeoutExpired:
        raise OSError('La versi\u00f3n nueva no respondi\u00f3. Sigues con la de siempre.')
    finally:
        if os.path.exists(nueva):
            os.remove(nueva)


# ---------------------------------------------------------------- mpv

def cargar_mpv():
    """libmpv-2.dll queda en la carpeta mpv, al lado de este archivo."""
    os.environ['PATH'] = os.path.join(AQUI, 'mpv') + os.pathsep + os.environ.get('PATH', '')
    import mpv
    return mpv


def imagen_cruda(d):
    """Lo que devuelve screenshot-raw, como QImage. Viene sin alfa, por eso pasa a RGB888."""
    return QImage(d['data'], d['w'], d['h'], d['stride'], QImage.Format_RGB32).convertToFormat(QImage.Format_RGB888)


def enderezar(img, p):
    """Los videos verticales traen un giro anotado. Segun el caso mpv ya lo aplico; si no, se aplica aqui."""
    def leer(n):
        try:
            return p._get_property('video-dec-params/' + n) or 0
        except Exception:
            return 0
    giro, ancho, alto = leer('rotate'), leer('dw'), leer('dh')
    if giro % 180 and (img.width() > img.height()) == (ancho > alto):
        return img.transformed(QTransform().rotate(giro))
    return img


def datos_de(p):
    """Datos del video abierto en un mpv. Solo trae lo que hay."""
    def leer(n):
        try:
            return p._get_property(n)
        except Exception:
            return None
    formato = str(leer('video-format') or '')
    formato = {'h264': 'H.264', 'hevc': 'HEVC', 'av1': 'AV1', 'vp9': 'VP9', 'vp8': 'VP8', 'mpeg4': 'MPEG-4',
               'mpeg2video': 'MPEG-2', 'prores': 'ProRes'}.get(formato, formato.upper())
    pix = '%s %s' % (leer('video-dec-params/pixelformat') or '', leer('video-dec-params/hw-pixelformat') or '')
    if formato and re.search(r'p010|p10|10le', pix):
        formato += ' 10 bits'
    ancho, alto = leer('video-dec-params/dw') or leer('width'), leer('video-dec-params/dh') or leer('height')
    if (leer('video-dec-params/rotate') or 0) % 180:
        ancho, alto = alto, ancho
    return {'formato': formato, 'tam': (ancho, alto) if ancho and alto else None,
            'fps': leer('container-fps') or 0, 'dur': leer('duration') or 0}


class Extractor(QThread):
    """Un mpv aparte, sin ventana ni sonido, que saca cuadros chicos para miniaturas y vista previa."""
    miniatura = Signal(str, object, float)      # ruta, imagen o None, duracion
    vista = Signal(str, float, object)

    def __init__(self, padre, lado):
        super().__init__(padre)
        self.lado, self.cola, self.pedido, self.abierto = lado, OrderedDict(), None, None
        self.hay, self.fin = threading.Condition(), False
        self.fallo = self.soltar = False
        self.suelto, self.listo = threading.Event(), threading.Event()

    def pedir_mini(self, ruta):
        with self.hay:
            self.cola.pop(ruta, None)
            self.cola[ruta] = 1         # la ultima pedida sale primero: es la que estas viendo
            self.hay.notify()

    def pedir_vista(self, ruta, segundo):
        with self.hay:
            self.pedido = (ruta, segundo)
            self.hay.notify()

    def olvidar(self):
        with self.hay:
            self.cola.clear()
            self.pedido = None

    def liberar(self, espera=4000):
        """Cierra el archivo que tenga abierto, para poder mandarlo a la Papelera."""
        if not self.isRunning():
            return
        self.suelto.clear()
        with self.hay:
            self.soltar, self.pedido = True, None
            self.hay.notify()
        self.suelto.wait(espera / 1000)

    def cerrar(self):
        with self.hay:
            self.fin = True
            self.hay.notify()
        self.wait(8000)

    def _abrir(self, p, ruta, inicio):
        self._parar(p)
        p['start'] = inicio
        self.listo.clear()
        p.command('loadfile', ruta, 'replace')
        limite = time.monotonic() + 8
        while not self.listo.wait(0.05):
            if self.fin or time.monotonic() > limite:
                return False
            if self.fallo:
                return False
        self.abierto = ruta
        return True

    def _parar(self, p):
        self.abierto, self.fallo = None, False
        p.command('stop')
        limite = time.monotonic() + 3
        while not p._get_property('idle-active') and time.monotonic() < limite:
            time.sleep(0.005)
        self.fallo = False

    def _cuadro(self, p):
        for _ in range(40):
            try:
                return enderezar(imagen_cruda(p.command('screenshot-raw', 'video')), p)
            except Exception:
                time.sleep(0.01)
        return None

    def run(self):
        mpv = cargar_mpv()
        p = mpv.MPV(vo='null', ao='null', aid='no', sid='no', pause=True, hr_seek='no', hwdec='no', config=False,
                    ytdl=False, idle=True, sub_auto='no', audio_file_auto='no', keep_open='yes', load_scripts=False,
                    vd_lavc_threads=2, vd_lavc_skiploopfilter='all',
                    vf='lavfi=[scale=w=%d:h=%d:force_original_aspect_ratio=decrease:force_divisible_by=2]'
                       % (self.lado, self.lado))
        self.fallo = False

        @p.event_callback('playback-restart')
        def _(e):
            self.listo.set()

        @p.event_callback('end-file')
        def _(e):
            self.fallo = True

        while True:
            with self.hay:
                while not (self.fin or self.soltar or self.pedido or self.cola):
                    self.hay.wait()
                if self.fin:
                    break
                soltar, self.soltar = self.soltar, False
                vista, self.pedido = self.pedido, None
                mini = None if soltar or vista else self.cola.popitem()[0]
            try:
                if soltar:
                    self._parar(p)
                    self.suelto.set()
                elif vista:
                    ruta, seg = vista
                    if self.abierto != ruta:
                        bien = self._abrir(p, ruta, str(seg))
                    else:
                        self.listo.clear()
                        p.command('seek', seg, 'absolute+keyframes')
                        bien = self.listo.wait(3)
                    img = self._cuadro(p) if bien else None
                    if img is not None:
                        self.vista.emit(ruta, seg, img)
                elif mini:
                    bien = self._abrir(p, mini, '10%')
                    img = self._cuadro(p) if bien else None
                    dur = (p._get_property('duration') or 0) if bien else 0
                    self._parar(p)      # no deja el video tomado
                    self.miniatura.emit(mini, img, float(dur))
            except Exception:
                if mini:
                    self.miniatura.emit(mini, None, 0.0)
        self.suelto.set()
        p.terminate()


class Pantalla(QOpenGLWidget):
    """Donde mpv dibuja el video."""
    cuadro = Signal()
    evento = Signal(str, object)
    OBSERVADOS = ('time-pos', 'duration', 'pause', 'speed', 'volume', 'mute', 'eof-reached', 'track-list',
                  'chapter-list', 'sub-visibility')

    def __init__(self, fuente=None):
        super().__init__()
        self.setMouseTracking(True)
        self.setMinimumSize(200, 120)
        self.mpv = cargar_mpv()
        opciones = dict(vo='libmpv', hwdec='auto-safe', keep_open='yes', idle=True, config=False, ytdl=False,
                        load_scripts=False, osc=False, osd_level=0, input_default_bindings=False,
                        input_vo_keyboard=False, volume_max=150, audio_pitch_correction=True, video_timing_offset=0, hr_seek='yes',
                        sub_auto='fuzzy', alang=IDIOMAS_AUDIO, slang=IDIOMAS_SUBS, sub_font_size=44, audio_fallback_to_null=True,
                        screenshot_format='png', screenshot_high_bit_depth=False)
        if fuente:
            opciones['sub_font'] = fuente       # solo para subtitulos sin estilo propio, como .srt
        self.p = self.mpv.MPV(**opciones)
        for nombre, valor in (('sub-fonts-dir', carpeta_fuente()), ('subs-fallback', 'yes'),
                              ('audio-client-name', NOMBRE)):
            try:
                self.p[nombre] = valor
            except Exception:
                pass
        try:
            self.p.command('apply-profile', 'high-quality')
        except Exception:
            pass
        self.contexto = None
        self.cuadro.connect(self._hay_cuadro)
        self.frameSwapped.connect(self._mostrado)
        for n in self.OBSERVADOS:
            self.p.observe_property(n, self._avisa)

        @self.p.event_callback('file-loaded')
        def _(e):
            self._emitir('cargado', self._get('path'))

        @self.p.event_callback('end-file')
        def _(e):
            try:
                razon = e.data.reason
            except AttributeError:
                razon = None
            if razon == 4:      # MPV_END_FILE_REASON_ERROR
                self._emitir('error', None)

    def _get(self, n):
        try:
            return self.p._get_property(n)
        except Exception:
            return None

    def _emitir(self, n, v):
        try:
            self.evento.emit(n, v)
        except RuntimeError:
            pass

    def _avisa(self, n, v):
        self._emitir(n, v)

    def initializeGL(self):
        if self.contexto:
            self.contexto.free()

        def direccion(_, nombre):
            d = self.context().getProcAddress(QByteArray(nombre))
            return int(d) if d else 0

        self._dir = self.mpv.MpvGlGetProcAddressFn(direccion)
        self.contexto = self.mpv.MpvRenderContext(self.p, 'opengl', opengl_init_params={'get_proc_address': self._dir})
        self.contexto.update_cb = self._pide

    def _pide(self):
        try:
            self.cuadro.emit()
        except RuntimeError:
            pass

    def _hay_cuadro(self):
        if self.contexto and self.contexto.update():
            self.update()

    def _mostrado(self):
        if self.contexto:
            self.contexto.report_swap()

    def paintGL(self):
        if self.contexto:
            r = self.devicePixelRatioF()
            self.contexto.render(flip_y=True, block_for_target_time=False, opengl_fbo={'w': round(self.width() * r), 'h': round(self.height() * r),
                                                          'fbo': self.defaultFramebufferObject()})

    def cerrar(self):
        if self.contexto:
            self.contexto.update_cb = None
            self.makeCurrent()
            self.contexto.free()
            self.doneCurrent()
            self.contexto = None
        self.p.terminate()


class Avisos(QObject):
    compartir = Signal(str, object, str)
    captura = Signal(object, str)       # ruta o imagen, error
    revisada = Signal(int, object, str, bool)   # version, contenido, error, pedida a mano
    instalada = Signal(str)             # error


class Tarea(QRunnable):
    def __init__(self, funcion):
        super().__init__()
        self.funcion = funcion

    def run(self):
        try:
            self.funcion()
        except RuntimeError:
            pass    # la ventana se cerro mientras cargaba

# ---------------------------------------------------------------- iconos

TRAZOS = {
    'play': '<path d="M8.5 5.5v13l10.5-6.5z" fill="COLOR"/>',
    'pausa': '<path d="M9 6v12M15 6v12" stroke-width="3"/>',
    'anterior': '<path d="M15 5l-7 7 7 7" stroke-width="2.4"/>',
    'siguiente': '<path d="M9 5l7 7-7 7" stroke-width="2.4"/>',
    'carpeta': '<path d="M3.5 18V6.5A1.5 1.5 0 0 1 5 5h4.5l2 2.5H19A1.5 1.5 0 0 1 20.500 9v9a1.5 1.5 0 0 1-1.5 1.5H5A1.5 1.5 0 0 1 3.5 18z"/>',
    'compartir': '<circle cx="18" cy="5.500" r="2.5"/><circle cx="6" cy="12" r="2.5"/><circle cx="18" cy="18.500" r="2.5"/><path d="M8.300 10.800l7.400-4.100M8.300 13.200l7.400 4.100"/>',
    'papelera': '<path d="M4.5 7h15M9.500 7V4.5h5V7M6.500 7l1 12.5h9l1-12.5M10.300 10.500v5.500M13.700 10.500v5.500"/>',
    'corazon': '<path d="M12 20S3.5 15 3.5 9.200A4.600 4.600 0 0 1 12 6.700a4.600 4.600 0 0 1 8.500 2.5C20.500 15 12 20 12 20z"/>',
    'like': '<path fill="COLOR" d="M12 20S3.5 15 3.5 9.200A4.600 4.600 0 0 1 12 6.700a4.600 4.600 0 0 1 8.500 2.5C20.500 15 12 20 12 20z"/>',
    'volumen': '<path d="M4 9.500v5h3.5L12 18.500v-13L7.500 9.500zM15.500 9a4.200 4.200 0 0 1 0 6M18 6.500a7.800 7.800 0 0 1 0 11"/>',
    'mudo': '<path d="M4 9.500v5h3.5L12 18.500v-13L7.500 9.500zM16 9.500l5 5M21 9.500l-5 5"/>',
    'camara': '<path d="M4.5 7.500H8l1.5-2.5h5L16 7.500h3.5A1.5 1.5 0 0 1 21 9v8.500a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 17.500V9a1.5 1.5 0 0 1 1.5-1.5z"/><circle cx="12" cy="13" r="3.5"/>',
    'subs': '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M6.500 12h4M13.5 12h4M6.500 15.500h7M16.500 15.500h1"/>',
    'nota': '<circle cx="7" cy="17.500" r="2.5"/><circle cx="17" cy="15.500" r="2.5"/><path d="M9.500 17.500V6.500l10-2v11"/>',
    'completa': '<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>',
    'achicar': '<path d="M9 4v5H4M15 4v5h5M9 20v-5H4M15 20v-5h5"/>',
    'minimizar': '<path d="M6 12h12"/>',
    'maximizar': '<rect x="6" y="6" width="12" height="12" rx="1"/>',
    'restaurar': '<rect x="5" y="9" width="10" height="10" rx="1"/><path d="M9 9V5h10v10h-4"/>',
    'cerrar': '<path d="M6 6l12 12M18 6L6 18"/>',
}


def dibujar_icono(p, rect, nombre, color):
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><g fill="none" stroke="COLOR" '
           'stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">%s</g></svg>' % TRAZOS[nombre])
    QSvgRenderer(QByteArray(svg.replace('COLOR', color).encode())).render(p, QRectF(rect))


def icono(nombre, color=TEXTO, apagado='#6a6a6a'):
    ic = QIcon()
    for modo, col in ((QIcon.Normal, color), (QIcon.Disabled, apagado)):
        for lado in (24, 36, 48, 72):
            pix = QPixmap(lado, lado)
            pix.fill(Qt.transparent)
            p = QPainter(pix)
            dibujar_icono(p, QRect(0, 0, lado, lado), nombre, col)
            p.end()
            ic.addPixmap(pix, modo)
    return ic


def imagen_app(lado):
    """Icono del programa: el del visor, con un play."""
    img = QImage(lado, lado, QImage.Format_ARGB32)
    img.fill(Qt.transparent)
    p = QPainter(img)
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">'
           '<rect x="4" y="10" width="56" height="44" rx="5" fill="#f2f2f2"/>'
           '<rect x="9" y="15" width="46" height="34" fill="#4a90c2"/><path d="M25 22v20l17-10z" fill="#ffffff"/>'
           '<path d="M46 60S31 51 31 41.5A7.800 7.800 0 0 1 46 38a7.800 7.800 0 0 1 15 3.5C61 51 46 60 46 60z"'
           ' fill="#ff4d6d" stroke="#f2f2f2" stroke-width="3"/></svg>')
    QSvgRenderer(QByteArray(svg.encode())).render(p, QRectF(0, 0, lado, lado))
    p.end()
    return img


# ---------------------------------------------------------------- miniaturas

class ModeloMinis(QAbstractListModel):
    def __init__(self, visor):
        super().__init__(visor)
        self.visor, self.rutas, self.lugar = visor, [], {}
        self.fotos, self.pedidas = {}, set()
        self.sacador = Extractor(self, 232)
        self.sacador.miniatura.connect(self._llego)
        self.sacador.start()

    def poner(self, rutas):
        self.beginResetModel()
        self.rutas = list(rutas)
        self.lugar = {r: i for i, r in enumerate(self.rutas)}
        self.endResetModel()

    def olvidar(self):
        self.sacador.olvidar()
        self.fotos.clear()
        self.pedidas.clear()

    def pedir(self, ruta):
        if ruta not in self.fotos and ruta not in self.pedidas:
            self.pedidas.add(ruta)
            self.sacador.pedir_mini(ruta)
        return self.fotos.get(ruta, (None, 0))

    def rowCount(self, padre=QModelIndex()):
        return 0 if padre.isValid() else len(self.rutas)

    def data(self, i, rol=Qt.DisplayRole):
        if i.isValid():
            ruta = self.rutas[i.row()]
            if rol == Qt.UserRole:
                return ruta
            if rol in (Qt.ToolTipRole, Qt.AccessibleTextRole):
                return os.path.basename(ruta)
        return None

    def _llego(self, ruta, img, dur):
        if ruta in self.pedidas:
            self.pedidas.discard(ruta)
            self.fotos[ruta] = (img, dur)
            n = self.lugar.get(ruta)
            if n is not None:
                self.dataChanged.emit(self.index(n), self.index(n))


class PintorMinis(QStyledItemDelegate):
    def __init__(self, visor):
        super().__init__(visor)
        self.visor = visor

    def sizeHint(self, op, i):
        return QSize(128, 84)

    def paint(self, p, op, i):
        v, ruta = self.visor, i.data(Qt.UserRole)
        marco = QRect(op.rect.x() + 6, op.rect.y() + 9, 116, 66)
        img, dur = v.modelo.pedir(ruta)
        actual = ruta == v.actual()
        p.save()
        p.setRenderHints(QPainter.SmoothPixmapTransform | QPainter.Antialiasing)
        p.fillRect(marco, QColor('#000000' if img is not None else '#333333'))
        p.setOpacity(1.0 if actual or op.state & QStyle.State_MouseOver else 0.7)
        if img is not None:
            tam = img.size().scaled(marco.size(), Qt.KeepAspectRatio)
            p.drawImage(QStyle.alignedRect(Qt.LeftToRight, Qt.AlignCenter, tam, marco), img)
        p.setOpacity(1.0)
        if actual:
            p.setPen(QColor(TEXTO))
            p.setBrush(Qt.NoBrush)
            p.drawRect(marco.adjusted(-2, -2, 1, 1))
            p.drawRect(marco.adjusted(-3, -3, 2, 2))
        pos, d2 = (v.pos, v.dur) if actual else v.posiciones.leer(ruta)
        dur = dur or d2
        if dur:
            texto = tiempo(dur)
            caja = QRect(0, 0, p.fontMetrics().horizontalAdvance(texto) + 8, 18)
            caja.moveBottomRight(marco.bottomRight() - QPoint(3, 6))
            p.setPen(Qt.NoPen)
            p.setBrush(QColor(0, 0, 0, 185))
            p.drawRoundedRect(caja, 3, 3)
            p.setPen(QColor(TEXTO))
            p.drawText(caja, Qt.AlignCenter, texto)
            if pos > 0:
                p.fillRect(QRect(marco.x(), marco.bottom() - 2, round(marco.width() * min(1, pos / dur)), 3), QColor(TEXTO))
        if v.likes and v.likes.tiene(ruta):
            dibujar_icono(p, QRect(marco.x() + 3, marco.bottom() - 25, 20, 20), 'like', ROJO)
        p.restore()


class TiraMinis(QListView):
    """La rueda avanza la tira hacia el lado."""

    def wheelEvent(self, e):
        b = self.horizontalScrollBar()
        b.setValue(b.value() - (e.angleDelta().y() or e.angleDelta().x()))
        e.accept()


class Recortado(QLabel):
    """Texto de una linea que se corta con puntos si no cabe."""

    def __init__(self):
        super().__init__()
        self.completo = ''
        self.setMinimumWidth(10)

    def poner(self, t):
        self.completo = t
        self.setToolTip(t)
        self._cortar()

    def resizeEvent(self, e):
        self._cortar()

    def _cortar(self):
        self.setText(self.fontMetrics().elidedText(self.completo, Qt.ElideMiddle, self.width()))

# ---------------------------------------------------------------- linea de tiempo

class Riel(QWidget):
    ir = Signal(float, bool)            # segundo, exacto
    guia = Signal(object, int)          # segundo o None, x

    def __init__(self):
        super().__init__()
        self.dur, self.pos, self.caps, self.mueve, self.encima = 0, 0, [], False, False
        self.setFixedHeight(26)
        self.setMouseTracking(True)
        self.setCursor(Qt.PointingHandCursor)
        self.setAccessibleName('L\u00ednea de tiempo')
        self.freno = QTimer(self, singleShot=True, interval=60)
        self.freno.timeout.connect(lambda: self.mueve and self.ir.emit(self.pos, False))

    def poner(self, pos, dur):
        if not self.mueve and (pos, dur) != (self.pos, self.dur):
            self.pos, self.dur = pos, dur
            self.update()

    def capitulos(self, caps):
        """[(segundo, nombre)]"""
        self.caps = caps
        self.update()

    def capitulo_en(self, s):
        return next((n for t, n in reversed(self.caps) if t <= s), '')

    def paintEvent(self, e):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        p.setPen(Qt.NoPen)
        alto = 6 if self.encima or self.mueve else 4
        y, w = 13 - alto / 2, self.width()
        cortes = [0.0] + [t for t, _ in self.caps if 0.5 < t < self.dur - 0.5] + [self.dur or 1]
        x = self.pos / self.dur * w if self.dur else 0
        for i in range(len(cortes) - 1):
            a, b = (c / cortes[-1] * w for c in cortes[i:i + 2])
            b -= 3 if i < len(cortes) - 2 else 0
            if b <= a:
                continue
            p.setBrush(QColor('#5a5a5a'))
            p.drawRoundedRect(QRectF(a, y, b - a, alto), 2, 2)
            if x > a:
                p.setBrush(QColor(TEXTO))
                p.drawRoundedRect(QRectF(a, y, min(b, x) - a, alto), 2, 2)
        if self.dur:
            p.setBrush(QColor(TEXTO))
            p.drawEllipse(QRectF(min(max(x, 7), w - 7) - 7, 6, 14, 14))

    def _segundo(self, e):
        return min(1.0, max(0.0, e.position().x() / max(1, self.width()))) * self.dur

    def mousePressEvent(self, e):
        if e.button() == Qt.LeftButton and self.dur:
            self.mueve, self.pos = True, self._segundo(e)
            self.ir.emit(self.pos, False)
            self.update()

    def mouseMoveEvent(self, e):
        self.encima = True
        if self.dur:
            s = self._segundo(e)
            self.guia.emit(s, round(e.position().x()))
            if self.mueve:
                self.pos = s
                if not self.freno.isActive():
                    self.freno.start()
        self.update()

    def mouseReleaseEvent(self, e):
        if self.mueve and e.button() == Qt.LeftButton:
            self.pos, self.mueve = self._segundo(e), False
            self.ir.emit(self.pos, True)
            if not self.rect().contains(e.position().toPoint()):
                self.leaveEvent(e)

    def leaveEvent(self, e):
        if not self.mueve:
            self.encima = False
            self.guia.emit(None, 0)
            self.update()


class Previa(QWidget):
    """El cuadrito que sale sobre la linea de tiempo."""

    def __init__(self, padre):
        super().__init__(padre)
        self.img, self.texto, self.cap = None, '', ''
        self.setAttribute(Qt.WA_TransparentForMouseEvents)
        self.resize(206, 142)
        self.hide()

    def paintEvent(self, e):
        p = QPainter(self)
        p.setRenderHints(QPainter.Antialiasing | QPainter.SmoothPixmapTransform)
        p.setPen(QColor(BORDE))
        p.setBrush(QColor(BARRA))
        p.drawRoundedRect(QRectF(self.rect()).adjusted(.5, .5, -.5, -.5), 8, 8)
        caja = QRect(5, 5, 196, 110)
        p.fillRect(caja, Qt.black)
        if self.img is not None:
            tam = self.img.size().scaled(caja.size(), Qt.KeepAspectRatio)
            p.drawImage(QStyle.alignedRect(Qt.LeftToRight, Qt.AlignCenter, tam, caja), self.img)
        fm, linea = p.fontMetrics(), QRect(8, 117, 190, 22)
        cap = fm.elidedText(self.cap, Qt.ElideRight, 184 - fm.horizontalAdvance(self.texto + '   ')) if self.cap else ''
        ancho = fm.horizontalAdvance(self.texto + ('   ' + cap if cap else ''))
        linea.setLeft((206 - ancho) // 2)
        p.setPen(QColor(TEXTO))
        p.drawText(linea, Qt.AlignVCenter | Qt.AlignLeft, self.texto)
        if cap:
            linea.setLeft(linea.left() + fm.horizontalAdvance(self.texto + '   '))
            linea.setWidth(190)
            p.setPen(QColor(SUAVE))
            p.drawText(linea, Qt.AlignVCenter | Qt.AlignLeft, cap)


class Volumen(QSlider):
    """Salta directo a donde haces clic."""

    def __init__(self):
        super().__init__(Qt.Horizontal)
        self.setRange(0, 150)
        self.setFixedWidth(84)
        self.setFocusPolicy(Qt.NoFocus)

    def _a(self, e):
        self.setValue(round((e.position().x() - 7) / max(1, self.width() - 14) * 150))
        self.sliderMoved.emit(self.value())

    def mousePressEvent(self, e):
        if e.button() == Qt.LeftButton:
            self.setSliderDown(True)
            self._a(e)

    def mouseMoveEvent(self, e):
        if self.isSliderDown():
            self._a(e)

    def mouseReleaseEvent(self, e):
        self.setSliderDown(False)

    def wheelEvent(self, e):
        e.ignore()


# ---------------------------------------------------------------- reproductor

class ReproductorWidget(QWidget):
    titulo = Signal(str)
    pantalla_completa = Signal(object)      # True, False o None para alternar
    mando = Signal(str)                     # 'min', 'max' o 'cerrar'

    ESTILO = '''
        * { REGULAR }
        #visor, #tira { background: FONDO; }
        #barra { background: BARRA; border-top: 1px solid BORDE; }
        QLabel { color: TEXTO; }
        #toma, #ajustes { color: SUAVE; LIGHT }
        #vacio { color: SUAVE; background: FONDO; padding: 40px; }
        QToolButton { background: transparent; border: 0; border-radius: 6px; padding: 6px; color: TEXTO; }
        QToolButton:hover { background: #404040; }
        QToolButton:pressed { background: #505050; }
        QToolButton:disabled { color: #6a6a6a; }
        QToolButton::menu-indicator { image: none; }
        #velocidad { BOLD min-width: 46px; min-height: 24px; }
        #velocidad[puesta="true"] { background: #4a4a4a; }
        #presentar { background: #484848; border-radius: 23px; }
        #presentar:hover { background: #5a5a5a; }
        #presentar:disabled { background: #333333; }
        QMenu { background: BARRA; color: TEXTO; border: 1px solid BORDE; padding: 4px; }
        QMenu::item { padding: 6px 26px 6px 24px; border-radius: 4px; }
        QMenu::item:selected { background: #484848; }
        QMenu::item:disabled { color: #7a7a7a; }
        QMenu::separator { height: 1px; background: BORDE; margin: 4px 8px; }
        #mandos { background: rgba(28, 28, 28, 215); border-radius: 8px; }
        #cerrar:hover { background: #c42b1c; }
        #play { background: rgba(0, 0, 0, 150); border: 2px solid TEXTO; border-radius: 44px; }
        #play:hover { background: rgba(0, 0, 0, 215); }
        #nombre { BOLD }
        #datos { background: rgba(28, 28, 28, 225); border-radius: 8px; padding: 12px 14px; }
        #aviso { background: rgba(60, 60, 60, 240); border-radius: 8px; padding: 9px 16px; }
        #tira { border: 0; border-top: 1px solid BORDE; }
        QScrollBar:horizontal { height: 8px; background: transparent; }
        QScrollBar::handle:horizontal { background: #5a5a5a; border-radius: 4px; min-width: 40px; }
        QScrollBar::add-line, QScrollBar::sub-line { width: 0; }
        QDialog { background: BARRA; }
        QDialog QPushButton { background: #484848; color: TEXTO; border: 1px solid BORDE; border-radius: 5px;
                              padding: 5px 18px; min-width: 56px; }
        QDialog QPushButton:hover { background: #5a5a5a; }
        QDialog QPushButton:default { border: 1px solid TEXTO; }
        QProgressBar { background: FONDO; color: TEXTO; border: 1px solid BORDE; border-radius: 4px; text-align: center; }
        QProgressBar::chunk { background: #6a6a6a; }
        QSlider::groove:horizontal { height: 4px; border-radius: 2px; background: #5a5a5a; }
        QSlider::sub-page:horizontal { height: 4px; border-radius: 2px; background: TEXTO; }
        QSlider::handle:horizontal { width: 14px; height: 14px; margin: -5px 0; border-radius: 7px; background: TEXTO; }
    '''

    def __init__(self, padre=None):
        super().__init__(padre)
        self.setObjectName('visor')
        self.setAttribute(Qt.WA_StyledBackground)
        caras = buscar_fuente()
        hoja = self.ESTILO
        for a, b in (('FONDO', FONDO), ('BARRA', BARRA), ('BORDE', BORDE), ('TEXTO', TEXTO), ('SUAVE', SUAVE),
                     ('REGULAR', css_fuente(caras['regular']) if caras else ''),
                     ('LIGHT', css_fuente(caras['light']) if caras else ''),
                     ('BOLD', css_fuente(caras['bold']) if caras else 'font-weight: 600;')):
            hoja = hoja.replace(a, b)
        self.setStyleSheet(hoja)
        self.setAcceptDrops(True)

        self.carpeta, self.todas, self.rutas, self.n = '', [], [], -1
        self.likes, self.solo_likes, self.copiador = None, False, None
        self.completa, self.compartido, self.tira_antes = False, None, True
        self.full, self.nueva, self.buscando = False, None, False
        self.pos, self.dur, self.pausado, self.vel, self.vol, self.mudo = 0.0, 0.0, True, 1.0, 100, False
        self.pistas, self.subs, self.auto, self.info, self.cargado, self.termino = [], True, True, {}, False, False
        self.error = ''
        self.posiciones, self.ultimo_guardado = Posiciones(), 0.0
        self.avisos = Avisos()
        self.avisos.compartir.connect(self._mostrar_compartir)
        self.avisos.captura.connect(self._capturado)
        self.avisos.revisada.connect(self._revisada)
        self.avisos.instalada.connect(self._instalada)

        self.lienzo = Pantalla(caras['regular'][0] if caras else 'Segoe UI')
        self.p = self.lienzo.p
        self.lienzo.evento.connect(self._evento)
        self.modelo = ModeloMinis(self)
        self.previo = Extractor(self, 392)
        self.previo.vista.connect(self._llego_previa)
        self._armar_tira()
        self._armar_barra()
        self.vacio = QLabel(self.lienzo, objectName='vacio')
        self.vacio.setAlignment(Qt.AlignCenter)
        self.vacio.setWordWrap(True)
        self.vacio.setAttribute(Qt.WA_TransparentForMouseEvents)
        self.datos = QLabel(self.lienzo, objectName='datos')
        self.datos.setTextFormat(Qt.RichText)
        self.datos.setAttribute(Qt.WA_TransparentForMouseEvents)
        self.datos.hide()
        self.mandos = QFrame(self.lienzo, objectName='mandos')
        self.mandos.setCursor(Qt.ArrowCursor)
        fm = QHBoxLayout(self.mandos)
        fm.setContentsMargins(4, 4, 4, 4)
        fm.setSpacing(4)
        self.b_min = self._boton('minimizar', 'Minimizar', lambda: self.mando.emit('min'), 22)
        self.b_max = self._boton('maximizar', 'Maximizar', lambda: self.mando.emit('max'), 22)
        self.b_cerrar = self._boton('cerrar', 'Cerrar', lambda: self.mando.emit('cerrar'), 22)
        self.b_cerrar.setObjectName('cerrar')
        for b in (self.b_min, self.b_max, self.b_cerrar):
            b.setFixedSize(40, 36)
            fm.addWidget(b)
        self.mandos.adjustSize()
        self.mandos.hide()
        self.b_play = self._boton('play', 'Reproducir  (Espacio)', self.pausar, 48)
        self.b_play.setObjectName('play')
        self.b_play.setParent(self.lienzo)
        self.b_play.setCursor(Qt.PointingHandCursor)
        self.b_play.setFixedSize(88, 88)
        self.b_play.hide()
        self.aviso = QLabel(self.lienzo, objectName='aviso')
        self.aviso.setAttribute(Qt.WA_TransparentForMouseEvents)
        self.aviso.hide()
        for w in (self.lienzo, self.mandos, self.b_min, self.b_max, self.b_cerrar, self.b_play, self.tira.viewport()):
            w.installEventFilter(self)
        self.reloj_aviso = QTimer(self, singleShot=True)
        self.reloj_aviso.timeout.connect(self.aviso.hide)

        caja = QVBoxLayout(self)
        caja.setContentsMargins(0, 0, 0, 0)
        caja.setSpacing(0)
        caja.addWidget(self.lienzo, 1)
        caja.addWidget(self.tira)
        caja.addWidget(self.barra)
        self.previa = Previa(self)

        self.reloj_mouse = QTimer(self, interval=150)
        self.reloj_mouse.timeout.connect(self._mirar_mouse)
        self.mouse, self.quieto = QPoint(), 0
        self.vigia = QFileSystemWatcher(self)
        self.vigia.directoryChanged.connect(lambda _: self.reloj_carpeta.start())
        self.reloj_carpeta = QTimer(self, singleShot=True, interval=600)
        self.reloj_carpeta.timeout.connect(self.recargar)
        self._atajos()
        self._pintar_todo()

    # ---- armado

    def _boton(self, nombre, ayuda, accion, lado=24):
        b = QToolButton()
        b.setIcon(icono(nombre))
        b.setIconSize(QSize(lado, lado))
        b.setToolTip(ayuda)
        b.setAccessibleName(ayuda)
        b.setFocusPolicy(Qt.NoFocus)
        b.clicked.connect(lambda: accion())
        return b

    def _armar_barra(self):
        self.barra = QFrame(objectName='barra')
        todo = QVBoxLayout(self.barra)
        todo.setContentsMargins(8, 4, 14, 6)
        todo.setSpacing(0)
        linea = QHBoxLayout()
        linea.setContentsMargins(6, 0, 0, 0)
        linea.setSpacing(12)
        self.t1, self.t2, self.riel = QLabel('0:00'), QLabel('0:00'), Riel()
        self.riel.ir.connect(self.saltar)
        self.riel.guia.connect(self._guia)
        linea.addWidget(self.t1)
        linea.addWidget(self.riel, 1)
        linea.addWidget(self.t2)
        todo.addLayout(linea)
        fila = QHBoxLayout()
        fila.setSpacing(4)
        todo.addLayout(fila)

        izq = QWidget()
        filai = QHBoxLayout(izq)
        filai.setContentsMargins(0, 0, 0, 0)
        filai.setSpacing(6)
        self.b_carpeta = self._boton('carpeta', 'Abrir la ubicaci\u00f3n del video\nClic derecho: Papelera y actualizaciones',
                                     self.explorar, 22)
        self.b_carpeta.setContextMenuPolicy(Qt.CustomContextMenu)
        self.b_carpeta.customContextMenuRequested.connect(lambda _: self._menu(self.b_carpeta, self._menu_carpeta))
        filai.addWidget(self.b_carpeta)
        col = QVBoxLayout()
        col.setSpacing(0)
        self.txt_nombre, self.txt_toma, self.txt_ajustes = Recortado(), Recortado(), Recortado()
        for w, id_ in ((self.txt_nombre, 'nombre'), (self.txt_toma, 'toma'), (self.txt_ajustes, 'ajustes')):
            w.setObjectName(id_)
            col.addWidget(w)
        filai.addLayout(col, 1)
        izq.setMinimumWidth(130)

        self.b_vel = QToolButton(objectName='velocidad')
        self.b_vel.setFocusPolicy(Qt.NoFocus)
        self.b_vel.setToolTip('Velocidad. E alterna 1,20x y 1,00x')
        self.b_vel.clicked.connect(lambda: self._menu(self.b_vel, self._menu_vel))
        self.b_vol = self._boton('volumen', 'Silenciar  (M)', self.silenciar)
        self.d_vol = Volumen()
        self.d_vol.setAccessibleName('Volumen')
        self.d_vol.sliderMoved.connect(self.poner_volumen)
        self.b_cap = self._boton('camara', 'Capturar este cuadro como foto  (C)', self.capturar)
        self.b_ant = self._boton('anterior', 'Video anterior  (A)', self.anterior)
        self.b_pre = self._boton('play', 'Reproducir  (Espacio)', self.pausar, 30)
        self.b_pre.setObjectName('presentar')
        self.b_pre.setFixedSize(46, 46)
        self.b_sig = self._boton('siguiente', 'Video siguiente  (D)', self.siguiente)
        self.b_sub = self._boton('subs', 'Subt\u00edtulos  (V)', lambda: self._menu(self.b_sub, self._menu_subs))
        self.b_aud = self._boton('nota', 'Pista de audio', lambda: self._menu(self.b_aud, self._menu_audio))
        self.b_like = self._boton('corazon', 'Me gusta  (W)', self.alternar_like, 28)
        self.b_comp = self._boton('compartir', 'Compartir  (S)', self.abrir_menu_compartir)
        self.b_ful = self._boton('completa', 'Pantalla completa  (F)', lambda: self.pantalla_completa.emit(None))
        self.ic_like = {False: icono('corazon'), True: icono('like', ROJO)}
        self.ic_play = {True: icono('play'), False: icono('pausa')}
        self.ic_vol = {False: icono('volumen'), True: icono('mudo')}
        self.ic_sub = {True: icono('subs'), False: icono('subs', '#8a8a8a')}
        self.ic_ful = {False: icono('completa'), True: icono('achicar')}

        der = QWidget()
        filad = QHBoxLayout(der)
        filad.setContentsMargins(0, 0, 0, 0)
        filad.addStretch()
        self.b_fav = QToolButton()
        self.b_fav.setToolButtonStyle(Qt.ToolButtonTextBesideIcon)
        self.b_fav.setIcon(icono('like', ROJO))
        self.b_fav.setIconSize(QSize(18, 18))
        self.b_fav.setToolTip('Opciones y favoritos')
        self.b_fav.setFocusPolicy(Qt.NoFocus)
        self.b_fav.clicked.connect(lambda: self._menu(self.b_fav, self._menu_favoritos))
        filad.addWidget(self.b_fav)

        fila.addWidget(izq, 1)
        for b in (self.b_vel, self.b_vol, self.d_vol, self.b_cap, 10, self.b_ant, self.b_pre, self.b_sig, 10,
                  self.b_sub, self.b_aud, self.b_like, self.b_comp, self.b_ful):
            fila.addSpacing(b) if isinstance(b, int) else fila.addWidget(b)
        fila.addWidget(der, 1)

    def _armar_tira(self):
        self.tira = TiraMinis(objectName='tira')
        self.tira.setFlow(QListView.LeftToRight)
        self.tira.setWrapping(False)
        self.tira.setUniformItemSizes(True)
        self.tira.setHorizontalScrollMode(QListView.ScrollPerPixel)
        self.tira.setVerticalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
        self.tira.setFixedHeight(98)
        self.tira.setMouseTracking(True)
        self.tira.setFocusPolicy(Qt.NoFocus)
        self.tira.setModel(self.modelo)
        self.tira.setItemDelegate(PintorMinis(self))
        self.tira.clicked.connect(lambda i: self.ir(i.row()))

    def _atajos(self):
        for teclas, accion in (
            (('Space',), self.pausar), (('D', 'PgDown', 'N'), self.siguiente), (('A', 'PgUp', 'P'), self.anterior),
            (('Right',), lambda: self.mover(5)), (('Left',), lambda: self.mover(-5)),
            (('Ctrl+Right',), lambda: self.mover(85)), (('Ctrl+Left',), lambda: self.mover(-85)),
            (('Up',), lambda: self.poner_volumen(self.vol + 5, True)),
            (('Down',), lambda: self.poner_volumen(self.vol - 5, True)),
            (('E',), lambda: self.poner_velocidad(1.0 if abs(self.vel - VEL_ANIME) < .001 else VEL_ANIME)),
            (('[',), lambda: self.poner_velocidad(self.vel - .05)), ((']',), lambda: self.poner_velocidad(self.vel + .05)),
            ((',',), lambda: self.paso(-1)), (('.',), lambda: self.paso(1)),
            (('W', 'L'), self.alternar_like), (('S',), self.abrir_menu_compartir), (('C',), self.capturar),
            (('Ctrl+C',), self.copiar), (('V',), self.alternar_subs), (('M',), self.silenciar),
            (('F', 'F11', 'Return', 'Enter'), lambda: self.pantalla_completa.emit(None)), (('T',), self.alternar_tira),
            (('Del',), self.borrar), (('Home',), lambda: self.saltar(0)), (('I',), self.alternar_datos),
            (('Ctrl+O',), self.elegir), (('Esc',), self.salir_completa),
        ):
            for t in teclas:
                a = QShortcut(QKeySequence(t), self, context=Qt.WidgetWithChildrenShortcut)
                a.setAutoRepeat(t in ('Right', 'Left', 'Up', 'Down', '[', ']', ',', '.'))
                a.activated.connect(accion)
        self.setFocusPolicy(Qt.StrongFocus)

    # ---- carpeta

    def abrir(self, ruta):
        ruta = os.path.abspath(ruta)
        if not os.path.exists(ruta):
            self.avisar('No se encuentra ' + os.path.basename(ruta))
            return
        carpeta = ruta if os.path.isdir(ruta) else os.path.dirname(ruta)
        self._recordar()
        if ruta != carpeta and extension(ruta) not in EXT_VIDEO:
            self.avisar('El reproductor no abre archivos ' + (extension(ruta) or 'sin extensi\u00f3n'))
            return
        if self.carpeta:
            self.vigia.removePath(self.carpeta)
        self.carpeta, self.solo_likes = carpeta, False
        self.modelo.olvidar()
        self.vigia.addPath(carpeta)
        self._listar()
        self.rutas = list(self.todas)
        self.modelo.poner(self.rutas)
        self.n = self.rutas.index(ruta) if ruta in self.rutas else (0 if self.rutas else -1)
        self.mostrar(ruta != carpeta)       # si abres una carpeta, espera a que le des play

    def _listar(self):
        try:
            nombres = [e.name for e in os.scandir(self.carpeta) if extension(e.name) in EXT_VIDEO and e.is_file()]
        except OSError as e:
            nombres = []
            self.avisar('No se pudo leer la carpeta: %s' % (e.strerror or e))
        self.todas = [os.path.join(self.carpeta, x) for x in sorted(nombres, key=orden_natural)]
        try:
            self.likes = Likes(self.carpeta)
        except OSError as e:
            self.avisar('No se pudo leer favoritas.txt: %s' % (e.strerror or e))
            if self.likes is None or os.path.dirname(self.likes.ruta) != self.carpeta:
                self.likes = Likes.__new__(Likes)
                self.likes.ruta, self.likes.nombres = os.path.join(self.carpeta, ARCHIVO_LIKES), OrderedDict()

    def recargar(self):
        """La carpeta cambio: videos nuevos, borrados, o favoritas.txt editado."""
        if not self.carpeta:
            return
        actual, antes = self.actual(), self.rutas
        self._listar()
        if self.solo_likes:
            a_la_vista = set(antes)
            self.rutas = [r for r in self.todas if self.likes.tiene(r) or r in a_la_vista]
        else:
            self.rutas = list(self.todas)
        for r in [r for r, (img, _) in self.modelo.fotos.items() if img is None]:
            del self.modelo.fotos[r]        # por si se estaba terminando de copiar
        if self.rutas != antes:
            self.modelo.poner(self.rutas)
            if actual in self.rutas:
                self.n = self.rutas.index(actual)
            else:
                self.n = min(max(self.n, 0), len(self.rutas) - 1)
                self.mostrar(False)
                return
        self._pintar_todo()
        self._mover_tira()

    def actual(self):
        return self.rutas[self.n] if 0 <= self.n < len(self.rutas) else None

    # ---- navegar

    def ir(self, n, tocar=None):
        if self.rutas and 0 <= n < len(self.rutas) and n != self.n:
            self._recordar()
            self.n = n
            self.mostrar(not self.pausado if tocar is None else tocar)

    def siguiente(self):
        if self.rutas:
            self.ir((self.n + 1) % len(self.rutas))

    def anterior(self):
        if self.rutas:
            self.ir((self.n - 1) % len(self.rutas))

    def mostrar(self, tocar):
        ruta = self.actual()
        self.pos, self.dur, self.pistas, self.info, self.cargado, self.error = 0.0, 0.0, [], {}, False, ''
        self.termino = False
        self.aviso.hide()
        self.riel.capitulos([])
        self.previo.olvidar()
        if ruta is None:
            self.p.command('stop')
            self.pausado = True
        else:
            self.pos, self.dur = self.posiciones.leer(ruta)
            self.p['start'] = str(self.pos) if self.pos else 'none'
            self.p['aid'] = self.p['sid'] = 'auto'
            self.pausado = not tocar
            self.p['pause'] = self.pausado
            self.p.command('loadfile', ruta, 'replace')
            if self.pos:
                self.avisar('Sigue donde quedaste, en %s. Inicio para verlo desde cero.' % tiempo(self.pos), 4000)
        self._pintar_todo()
        self._mover_tira()

    def _recordar(self, a_disco=True):
        ruta = self.actual()
        if ruta and self.cargado:
            self.posiciones.poner(ruta, 0 if self.termino else self.pos, self.dur)
            if a_disco:
                self.posiciones.guardar()

    # ---- lo que cuenta mpv

    def _evento(self, n, v):
        if n == 'cargado':
            if v and self.actual() and os.path.normcase(os.path.abspath(v)) == os.path.normcase(self.actual()):
                self.cargado = True
                if self.lienzo._get('pause') != self.pausado:   # mpv pausa solo al terminar el anterior
                    self.p['pause'] = self.pausado
                self.dur = float(self.lienzo._get('duration') or 0)
                self._leer_info()
                QTimer.singleShot(700, self._leer_info)     # ya decodifico el primer cuadro
                self._pintar_todo()
        elif n == 'error':
            if self.actual():
                self.error = 'No se pudo abrir %s.\nPuede estar da\u00f1ado o incompleto.' % os.path.basename(self.actual())
                self.pausado = True
                self._pintar_todo()
        elif n == 'time-pos':
            if v is not None and self.cargado:
                self.pos = float(v)
                self._pintar_tiempo()
                if time.monotonic() - self.ultimo_guardado > 10:
                    self.ultimo_guardado = time.monotonic()
                    self._recordar()
        elif n == 'duration':
            if v and self.cargado:
                self.dur = float(v)
                self._pintar_tiempo()
        elif n == 'pause':
            if self.cargado and bool(v) != self.pausado:
                self.pausado = bool(v)
                self._pintar_todo()
            self._no_dormir()
        elif n == 'speed':
            self.vel = float(v or 1)
            self._pintar_todo()
        elif n == 'volume' and v is not None:
            self.vol = round(v)
            self._pintar_todo()
        elif n == 'mute':
            self.mudo = bool(v)
            self._pintar_todo()
        elif n == 'sub-visibility':
            self.subs = bool(v)
            self._pintar_todo()
        elif n == 'track-list':
            self.pistas = v or []
            self._pintar_todo()
        elif n == 'chapter-list':
            self.riel.capitulos([(c.get('time') or 0, c.get('title') or '') for c in v or []])
        elif n == 'eof-reached':
            self.termino = bool(v) and self.cargado
            if self.termino:
                self._recordar()
                if self.auto and self.n < len(self.rutas) - 1 and not self.riel.mueve:
                    self.ir(self.n + 1, True)
                else:
                    self._pintar_todo()

    def _leer_info(self):
        if self.cargado:
            self.info = datos_de(self.p)
            self._pintar_info()

    def _no_dormir(self):
        """Mientras reproduce, Windows no apaga la pantalla."""
        if sys.platform == 'win32':
            import ctypes
            ctypes.windll.kernel32.SetThreadExecutionState(
                0x80000000 | (0 if self.pausado or not self.actual() else 0x3))

    # ---- reproducir

    def pausar(self):
        if not self.actual() or self.error:
            return
        if self.termino:
            self.saltar(0)
            self.p['pause'] = False
        else:
            self.p['pause'] = not self.pausado

    def saltar(self, s, exacto=True):
        if not self.cargado:
            return
        self.pos, self.termino = min(max(0.0, s), self.dur or s), False
        self.p.command_async('seek', self.pos, 'absolute+exact' if exacto else 'absolute+keyframes')
        self._pintar_tiempo()

    def mover(self, d):
        if self.cargado:
            self.saltar(self.pos + d)
            if self.completa and not self.barra.isVisible():
                self.avisar('%s / %s' % (tiempo(self.pos), tiempo(self.dur)), 900)

    def paso(self, d):
        if self.cargado:
            self.p.command_async('frame-step' if d > 0 else 'frame-back-step')

    def poner_velocidad(self, v):
        v = round(min(4.0, max(.25, v)), 2)
        self.p['speed'] = v
        self.avisar('Velocidad ' + por(v), 1100)

    def poner_volumen(self, v, avisa=False):
        v = min(150, max(0, round(v)))
        self.vol = v
        self.p['mute'] = False
        self.p['volume'] = v
        if avisa:
            self.avisar('Volumen %d%%' % v, 1100)

    def silenciar(self):
        self.p['mute'] = not self.mudo
        self.avisar('Con sonido' if self.mudo else 'Silencio', 1100)

    def alternar_subs(self):
        if self._de('sub'):
            si = not self.subs
            if si and not any(t.get('selected') for t in self._de('sub')):
                self.p['sid'] = self._de('sub')[0]['id']
            self.p['sub-visibility'] = si
            self.avisar('Subt\u00edtulos a la vista' if si else 'Sin subt\u00edtulos', 1300)

    # ---- menus

    def _menu(self, boton, llenar):
        m = QMenu(self)
        m.setAttribute(Qt.WA_DeleteOnClose)
        llenar(m)
        self.menu = m
        m.destroyed.connect(lambda: setattr(self, 'menu', None) if self.menu is m else None)
        tam = m.sizeHint()
        m.popup(boton.mapToGlobal(QPoint((boton.width() - tam.width()) // 2, -tam.height() - 6)))

    menu = None

    @staticmethod
    def _opcion(m, texto, accion, marcada=None, activa=True):
        a = m.addAction(texto.replace('&', '&&'), accion)
        if marcada is not None:
            a.setCheckable(True)
            a.setChecked(bool(marcada))
        a.setEnabled(bool(activa))

    def _menu_carpeta(self, m):
        self._opcion(m, 'Abrir la ubicaci\u00f3n del video', self.explorar, activa=self.carpeta)
        self._opcion(m, 'Enviar a la Papelera\tSupr', self.borrar, activa=self.actual())
        m.addSeparator()
        texto = '\u25cf Actualizar a la versi\u00f3n %d' % self.nueva[0] if self.nueva else \
            'Buscar actualizaci\u00f3n   (versi\u00f3n %d)' % VERSION
        self._opcion(m, texto, self.actualizar, activa=not self.buscando)

    def actualizar(self):
        if self.nueva:
            self._ofrecer()
        else:
            self.buscar_update(True)

    def buscar_update(self, a_mano):
        if self.buscando:
            return
        self.buscando = True
        if a_mano:
            self.avisar('Buscando actualizaci\u00f3n...')

        def revisar():
            try:
                version, datos = bajar_nueva()
                self.avisos.revisada.emit(version, datos, '', a_mano)
            except Exception as e:
                self.avisos.revisada.emit(0, None, str(e) or type(e).__name__, a_mano)

        QThreadPool.globalInstance().start(Tarea(revisar))

    def _revisada(self, version, datos, error, a_mano):
        self.buscando = False
        if error:
            if a_mano:
                self.aviso.hide()
                QMessageBox.warning(self, NOMBRE, error)
            return
        self.nueva = (version, datos) if version > VERSION else None
        self._punto(bool(self.nueva))
        if not self.nueva:
            if a_mano:
                self.avisar('Ya tienes la \u00faltima versi\u00f3n (%d).' % VERSION)
        elif a_mano:
            self._ofrecer()
        else:
            self.avisar('Hay una versi\u00f3n nueva. Clic derecho en la carpeta para instalarla.', 5000)

    def _ofrecer(self):
        version, datos = self.nueva
        self.p['pause'] = self.pausado = True
        self._pintar_todo()
        caja = QMessageBox(QMessageBox.Question, NOMBRE, 'Hay una versi\u00f3n nueva (%d; tienes la %d).\n'
                           '\u00bfInstalarla? El reproductor se cierra y vuelve a abrir.' % (version, VERSION), parent=self)
        si = caja.addButton('S\u00ed', QMessageBox.YesRole)
        caja.addButton('No', QMessageBox.NoRole)
        caja.exec()
        if caja.clickedButton() != si:
            return
        self.buscando = True
        self.avisar('Instalando la versi\u00f3n %d...' % version, 90000)

        def instalar():
            try:
                instalar_nueva(datos)
                self.avisos.instalada.emit('')
            except Exception as e:
                self.avisos.instalada.emit(str(e) or type(e).__name__)

        QThreadPool.globalInstance().start(Tarea(instalar))

    def _instalada(self, error):
        self.buscando = False
        self.aviso.hide()
        if error:
            QMessageBox.warning(self, NOMBRE, error)
            return
        ventana, ruta = self.window(), self.actual()
        self._recordar()
        ventana.servidor.close()        # si no, el nuevo le entrega el video a este y se cierra
        subprocess.Popen([sys.executable, os.path.abspath(__file__)] + ([ruta] if ruta else []))
        ventana.close()

    def _punto(self, si):
        ic = icono('carpeta')
        if si:
            pix = ic.pixmap(48, 48)
            p = QPainter(pix)
            p.setRenderHint(QPainter.Antialiasing)
            p.setPen(Qt.NoPen)
            p.setBrush(QColor(ROJO))
            p.drawEllipse(QRectF(pix.width() * .64, 0, pix.width() * .36, pix.width() * .36))
            p.end()
            ic = QIcon(pix)
        self.b_carpeta.setIcon(ic)

    def _menu_vel(self, m):
        for v in (2.0, 1.5, 1.2, 1.0, .75, .5):
            self._opcion(m, por(v) + ('  normal' if v == 1 else '') + ('\tE' if v == VEL_ANIME else ''),
                         lambda v=v: self.poner_velocidad(v), abs(self.vel - v) < .001)

    def _de(self, tipo):
        return [t for t in self.pistas if t.get('type') == tipo and not t.get('albumart')]

    @staticmethod
    def _nombre_pista(t):
        idiomas = {'spa': 'Espa\u00f1ol', 'es': 'Espa\u00f1ol', 'es-419': 'Espa\u00f1ol latino', 'es-ES': 'Espa\u00f1ol de Espa\u00f1a',
                   'jpn': 'Japon\u00e9s', 'ja': 'Japon\u00e9s', 'eng': 'Ingl\u00e9s', 'en': 'Ingl\u00e9s', 'por': 'Portugu\u00e9s',
                   'pt': 'Portugu\u00e9s', 'fre': 'Franc\u00e9s', 'fra': 'Franc\u00e9s', 'ger': 'Alem\u00e1n', 'deu': 'Alem\u00e1n',
                   'ita': 'Italiano', 'kor': 'Coreano', 'chi': 'Chino', 'zho': 'Chino'}
        lang = t.get('lang') or ''
        partes = [idiomas.get(lang, lang if lang != 'und' else '')]
        titulo = t.get('title') or ''
        if titulo and titulo != partes[0]:
            partes.append(titulo)
        partes = [x for x in partes if x] or ['Pista %d' % t['id']]
        if t.get('type') == 'audio' and t.get('demux-channel-count'):
            c = t['demux-channel-count']
            partes.append({1: 'mono', 2: 'est\u00e9reo', 6: '5.1', 8: '7.1'}.get(c, '%d canales' % c))
        if t.get('type') == 'sub' and t.get('external'):
            partes.append('archivo aparte')
        return ', '.join(partes)

    def _elegir_pista(self, t):
        sub = t['type'] == 'sub'
        self.p['sid' if sub else 'aid'] = t['id']
        if sub:
            self.p['sub-visibility'] = True
        if t.get('lang'):       # y lo prefiere tambien en el proximo capitulo
            self.p['slang' if sub else 'alang'] = [t['lang']] + (IDIOMAS_SUBS if sub else IDIOMAS_AUDIO).split(',')

    def _menu_subs(self, m):
        for t in self._de('sub'):
            self._opcion(m, self._nombre_pista(t), lambda t=t: self._elegir_pista(t), self.subs and t.get('selected'))
        if self._de('sub'):
            self._opcion(m, 'Sin subt\u00edtulos\tV', lambda: self.p.__setitem__('sub-visibility', False), not self.subs)
            m.addSeparator()
        self._opcion(m, 'Cargar un archivo de subt\u00edtulos\u2026', self.elegir_sub)

    def _menu_audio(self, m):
        for t in self._de('audio'):
            self._opcion(m, self._nombre_pista(t), lambda t=t: self._elegir_pista(t), t.get('selected'))
        if not self._de('audio'):
            self._opcion(m, 'Este video no tiene audio', lambda: None, activa=False)

    def _menu_favoritos(self, m):
        marcados = bool(self.con_like())
        self._opcion(m, 'Ver solo favoritos', self.alternar_solo_likes, self.solo_likes, marcados or self.solo_likes)
        self._opcion(m, 'Copiar los favoritos a una carpeta\u2026', self.copiar_videos, activa=marcados)
        self._opcion(m, 'Abrir favoritas.txt', self.abrir_txt,
                     activa=bool(self.likes and os.path.exists(self.likes.ruta)))
        m.addSeparator()
        self._opcion(m, 'Abrir video\u2026\tCtrl+O', self.elegir)
        self._opcion(m, 'Miniaturas\tClic derecho', self.alternar_tira, not self.tira.isHidden())
        self._opcion(m, 'Datos del video\tI', self.alternar_datos, not self.datos.isHidden(), self.actual())
        self._opcion(m, 'Pasar solo al siguiente al terminar', lambda: setattr(self, 'auto', not self.auto), self.auto)

    def abrir_menu_compartir(self):
        if self.actual():
            self._menu(self.b_comp, self._menu_compartir)

    def _menu_compartir(self, m):
        self._opcion(m, 'Abrir con\u2026', self.abrir_con)
        self._opcion(m, 'Enviar a otra aplicaci\u00f3n\u2026', self.compartir)
        m.addSeparator()
        self._opcion(m, 'Copiar este cuadro\tCtrl+C', self.copiar, activa=self.cargado)
        self._opcion(m, 'Guardar este cuadro como foto\tC', self.capturar, activa=self.cargado)

    # ---- likes

    def alternar_like(self):
        ruta = self.actual()
        if not ruta:
            return
        try:
            puesto = self.likes.alternar(ruta)
        except OSError as e:
            self.avisar('No se guard\u00f3 el like: no se puede escribir en esta carpeta (%s)' % (e.strerror or e), 6000)
            return
        self._pintar_todo()
        if self.completa:
            self.avisar(('\u2665  ' if puesto else 'Sin like: ') + os.path.basename(ruta), 1200)

    def con_like(self):
        return [r for r in self.todas if self.likes.tiene(r)] if self.likes else []

    def alternar_solo_likes(self):
        actual = self.actual()
        if not self.solo_likes and not self.con_like():
            self.avisar('Todav\u00eda no hay favoritos en esta carpeta. Marca uno con W.')
            return
        self._recordar()
        self.solo_likes = not self.solo_likes
        self.rutas = self.con_like() if self.solo_likes else list(self.todas)
        self.modelo.poner(self.rutas)
        self.n = self.rutas.index(actual) if actual in self.rutas else 0
        if actual in self.rutas:
            self._pintar_todo()
            self._mover_tira()
        else:
            self.mostrar(not self.pausado)

    def copiar_videos(self):
        rutas = self.con_like()
        if not rutas or self.copiador:
            return
        destino = QFileDialog.getExistingDirectory(self, 'Elige d\u00f3nde copiar los favoritos', self.carpeta)
        if not destino:
            return
        if os.path.normcase(os.path.abspath(destino)) == os.path.normcase(self.carpeta):
            self.avisar('Elige una carpeta distinta de la que est\u00e1s viendo.')
            return
        dlg = QProgressDialog('Copiando\u2026', 'Cancelar', 0, len(rutas), self)
        dlg.setWindowTitle('Copiar favoritos')
        dlg.setWindowModality(Qt.WindowModal)
        dlg.setMinimumDuration(400)
        dlg.setAutoClose(False)
        dlg.setAutoReset(False)
        hilo = self.copiador = Copiador(rutas, destino, self)

        def avance(i, nombre):
            dlg.setValue(i)
            dlg.setLabelText('Copiando %s (%d de %d)' % (nombre, i + 1, len(rutas)))

        def listo(copiadas, saltadas, errores):
            dlg.canceled.disconnect()
            dlg.close()
            dlg.deleteLater()
            hilo.wait()
            self.copiador = None
            partes = ['Copiados: %d' % copiadas]
            if saltadas:
                partes.append('ya estaban: %d' % saltadas)
            if hilo.cancelar:
                partes.append('cancelado antes de terminar')
            if errores:
                QMessageBox.warning(self, 'Copiar favoritos', '%s.\n\nNo se pudieron copiar %d:\n%s'
                                    % (', '.join(partes), len(errores), '\n'.join(errores[:10])))
            else:
                self.avisar(', '.join(partes) + '.', 4500)

        dlg.canceled.connect(lambda: setattr(hilo, 'cancelar', True))
        hilo.avance.connect(avance)
        hilo.listo.connect(listo)
        hilo.start()

    def abrir_txt(self):
        QDesktopServices.openUrl(QUrl.fromLocalFile(self.likes.ruta))

    # ---- archivos

    def elegir(self):
        filtro = 'Videos (%s);;Todos los archivos (*)' % ' '.join('*' + e for e in sorted(EXT_VIDEO))
        ruta, _ = QFileDialog.getOpenFileName(self, 'Abrir video', self.carpeta, filtro)
        if ruta:
            self.abrir(ruta)

    def elegir_sub(self):
        filtro = 'Subt\u00edtulos (%s);;Todos los archivos (*)' % ' '.join('*' + e for e in sorted(EXT_SUB))
        ruta, _ = QFileDialog.getOpenFileName(self, 'Cargar subt\u00edtulos', self.carpeta, filtro)
        if ruta:
            self.cargar_sub(ruta)

    def cargar_sub(self, ruta):
        if not self.cargado:
            return
        try:
            self.p.command('sub-add', os.path.abspath(ruta), 'select')
            self.p['sub-visibility'] = True
            self.avisar('Subt\u00edtulos: ' + os.path.basename(ruta))
        except Exception:
            self.avisar('No se pudieron leer los subt\u00edtulos de ' + os.path.basename(ruta), 5000)

    def explorar(self):
        ruta = self.actual()
        if ruta and sys.platform == 'win32':
            subprocess.Popen('explorer /select,"%s"' % ruta)
        elif self.carpeta:
            QDesktopServices.openUrl(QUrl.fromLocalFile(self.carpeta))

    def abrir_con(self):
        ruta = self.actual()
        if ruta:
            self.p['pause'] = True
            try:
                abrir_con(ruta, int(self.window().winId()))
            except Exception as e:
                self.avisar('No se pudo abrir la lista de aplicaciones: %s' % e, 6000)

    def compartir(self):
        ruta = self.actual()
        if not ruta:
            return

        def preparar():
            try:
                self.avisos.compartir.emit(ruta, archivo_para_compartir(ruta), '')
            except RuntimeError:
                raise
            except Exception as e:
                self.avisos.compartir.emit(ruta, None, str(e) or type(e).__name__)

        QThreadPool.globalInstance().start(Tarea(preparar))

    def _mostrar_compartir(self, ruta, archivo, error):
        if archivo is not None:
            try:
                ventana = int(self.window().winId())
                if self.compartido:
                    self.compartido[0].remove_data_requested(self.compartido[1])
                    self.compartido = None
                self.compartido = compartir_windows(archivo, os.path.basename(ruta), ventana)
                return
            except Exception as e:
                error = str(e) or type(e).__name__
        self.avisar('No se pudo abrir el panel Compartir de Windows (%s). Prueba con Abrir con.' % error, 7000)

    def _pedir_cuadro(self, listo, *orden):
        """La captura corre en segundo plano y no frena el video."""
        def llego(error, resultado):
            try:
                self.avisos.captura.emit(None if error else listo(resultado), str(error) if error else '')
            except RuntimeError:
                pass
        try:
            self.p.command_async(*orden, callback=llego)
        except Exception as e:
            self._capturado(None, str(e))

    def capturar(self):
        if not self.cargado:
            return
        base = QStandardPaths.writableLocation(QStandardPaths.PicturesLocation) or os.path.expanduser('~')
        carpeta = os.path.join(base, CARPETA_CAPTURAS)
        try:
            os.makedirs(carpeta, exist_ok=True)
        except OSError as e:
            self.avisar('No se pudo crear %s: %s' % (carpeta, e.strerror or e), 6000)
            return
        nombre = '%s %s' % (os.path.splitext(os.path.basename(self.actual()))[0], tiempo(self.pos).replace(':', '-'))
        ruta, i = os.path.join(carpeta, nombre + '.png'), 2
        while os.path.exists(ruta):
            ruta, i = os.path.join(carpeta, '%s (%d).png' % (nombre, i)), i + 1
        self._pedir_cuadro(lambda _: ruta, 'screenshot-to-file', ruta, 'video')     # sin subtitulos

    def copiar(self):
        if self.cargado:
            self._pedir_cuadro(lambda r: enderezar(imagen_cruda(r), self.p), 'screenshot-raw', 'video')

    def _capturado(self, que, error):
        if isinstance(que, QImage):
            QApplication.clipboard().setImage(que)
            self.avisar('Cuadro copiado: %d \u00d7 %d. P\u00e9galo con Ctrl+V.' % (que.width(), que.height()))
        elif que and os.path.exists(que):
            self.avisar('Foto guardada en Im\u00e1genes, %s: %s' % (CARPETA_CAPTURAS, os.path.basename(que)))
        else:
            self.avisar('No se pudo capturar el cuadro. ' + error, 5000)

    def borrar(self):
        ruta = self.actual()
        if not ruta:
            return
        nombre, seguia, pos = os.path.basename(ruta), not self.pausado, self.pos
        self.cargado = False
        self.p.command('stop')      # Windows no deja borrar un archivo abierto
        limite = time.monotonic() + 2
        while not self.lienzo._get('idle-active') and time.monotonic() < limite:
            time.sleep(0.01)
        self.previo.liberar()
        self.modelo.sacador.liberar()
        bien = QFile.moveToTrash(ruta) if os.path.exists(ruta) else True
        if not bien or os.path.exists(ruta):
            self.posiciones.poner(ruta, pos, self.dur)
            self.mostrar(False)
            self.avisar('No se pudo enviar %s a la Papelera. Puede estar en uso, protegido o en una unidad sin Papelera.'
                        % nombre, 6000)
            return
        self.posiciones.poner(ruta, 0, 0)
        self.todas = [r for r in self.todas if r != ruta]
        self.rutas = [r for r in self.rutas if r != ruta]
        self.modelo.poner(self.rutas)
        self.n = min(self.n, len(self.rutas) - 1)       # queda el que seguia
        self.mostrar(seguia)
        self.avisar(nombre + ' se envi\u00f3 a la Papelera.')

    # ---- paneles y avisos

    def alternar_tira(self):
        self.tira.setVisible(self.tira.isHidden())
        if self.completa:
            self._acomodar_barra()
        QTimer.singleShot(0, self._mover_tira)

    def _mover_tira(self):
        if self.tira.isVisible() and self.n >= 0:
            self.tira.scrollTo(self.modelo.index(self.n), QListView.PositionAtCenter)
            self.tira.viewport().update()

    def alternar_datos(self):
        self.datos.setVisible(self.datos.isHidden() and self.actual() is not None)
        self._pintar_info()

    def _guia(self, segundo, x):
        ruta = self.actual()
        if segundo is None or not ruta or not self.cargado:
            self.previa.hide()
            return
        if not self.previo.isRunning():
            self.previo.start()
        if self.previa.isHidden():
            self.previa.img = None
        self.previa.texto, self.previa.cap = tiempo(segundo), self.riel.capitulo_en(segundo)
        o = self.riel.mapTo(self, QPoint(x, 0))
        self.previa.move(max(6, min(self.width() - self.previa.width() - 6, o.x() - self.previa.width() // 2)),
                         o.y() - self.previa.height() - 4)
        self.previa.show()
        self.previa.raise_()
        self.previa.update()
        self.previo.pedir_vista(ruta, segundo)

    def _llego_previa(self, ruta, segundo, img):
        if ruta == self.actual() and self.previa.isVisible():
            self.previa.img = img
            self.previa.update()

    def _mirar_esquina(self, punto):
        self.mandos.hide()      # en pantalla completa no hay botones

    def eventFilter(self, w, e):
        t = e.type()
        if t in (QEvent.MouseButtonPress, QEvent.MouseButtonDblClick) and e.button() == Qt.RightButton:
            self.alternar_tira()
            return True
        if w in (self.lienzo, self.mandos, self.b_min, self.b_max, self.b_cerrar):
            if t == QEvent.MouseMove:
                self._mirar_esquina(w.mapTo(self.lienzo, e.position().toPoint()) if w is not self.lienzo
                                    else e.position().toPoint())
            elif t == QEvent.Leave:
                self._mirar_esquina(self.lienzo.mapFromGlobal(QCursor.pos()))
        if w is self.lienzo:
            if t == QEvent.MouseButtonPress and e.button() == Qt.LeftButton:
                self.pausar()
                return True
            if t == QEvent.MouseButtonDblClick and e.button() == Qt.LeftButton:
                self.pausar()       # deshace la pausa del primer clic
                self.pantalla_completa.emit(None)      # como en VLC
                return True
            if t == QEvent.Wheel:
                giro = e.angleDelta().y()
                if giro:
                    self.poner_volumen(self.vol + (5 if giro > 0 else -5), True)
                return True
            if t == QEvent.Resize:
                QTimer.singleShot(0, self._ubicar_flotantes)
        return super().eventFilter(w, e)

    def _ubicar_flotantes(self):
        z = self.lienzo
        self.vacio.setGeometry(z.rect())
        self.mandos.move(z.width() - self.mandos.width() - 14, 14)
        self.b_play.move((z.width() - self.b_play.width()) // 2, (z.height() - self.b_play.height()) // 2)
        self._ubicar_aviso()

    def avisar(self, texto, ms=3000):
        self.aviso.setText(texto)
        self.aviso.setWordWrap(False)
        self.aviso.setMinimumWidth(0)
        self.aviso.setMaximumWidth(16777215)
        self.aviso.adjustSize()
        ancho = self.lienzo.width() - 40
        if self.aviso.width() > ancho:
            self.aviso.setWordWrap(True)
            self.aviso.setFixedWidth(max(160, ancho))
            self.aviso.adjustSize()
        self._ubicar_aviso()
        self.aviso.show()
        self.aviso.raise_()
        self.reloj_aviso.start(ms)

    def _ubicar_aviso(self):
        abajo = 30 + (self.barra.height() if self.completa and self.tira.isHidden() and self.barra.isVisible() else 0)
        self.aviso.move((self.lienzo.width() - self.aviso.width()) // 2,
                        self.lienzo.height() - self.aviso.height() - abajo)

    # ---- pintar

    def _pintar_tiempo(self):
        a, b = tiempo(self.riel.pos if self.riel.mueve else self.pos), tiempo(self.dur)
        if (a, b) != (self.t1.text(), self.t2.text()):
            for t, x in ((self.t1, a), (self.t2, b)):
                t.setText(x)
                t.setMinimumWidth(t.fontMetrics().horizontalAdvance(re.sub('[0-9]', '0', b)))    # no baila
            if self.tira.isVisible() and self.n >= 0:
                self.tira.update(self.modelo.index(self.n))
        self.riel.poner(self.pos, self.dur)

    def _pintar_info(self):
        ruta, d = self.actual(), self.info
        peso = ''
        if ruta:
            try:
                mb = os.path.getsize(ruta) / 1048576
                peso = corto(mb / 1024) + ' GB' if mb >= 1024 else corto(mb, 1 if mb < 100 else 0) + ' MB' if mb >= 100 \
                    else corto(mb) + ' MB'
            except OSError:
                pass
        tam = '%d \u00d7 %d' % d['tam'] if d.get('tam') else ''
        fps = corto(d['fps'], 3) + ' fps' if d.get('fps') else ''
        self.txt_toma.poner('   '.join(x for x in (d.get('formato', ''), tam, fps) if x))
        self.txt_ajustes.poner('%d de %d   %s' % (self.n + 1, len(self.rutas), peso) if ruta else '')
        if not ruta:
            self.datos.hide()
        elif not self.datos.isHidden():
            def pista(tipo, nada):
                return next((self._nombre_pista(t) for t in self._de(tipo) if t.get('selected')), nada)
            filas = [('Video', '%d de %d' % (self.n + 1, len(self.rutas))), ('Formato', d.get('formato')),
                     ('Tama\u00f1o', tam), ('Cuadros', fps), ('Duraci\u00f3n', tiempo(self.dur)), ('Peso', peso),
                     ('Audio', pista('audio', 'No tiene')), ('Subt\u00edtulos', pista('sub', 'No tiene')),
                     ('Decodifica', {'no': 'el procesador'}.get(self.lienzo._get('hwdec-current') or 'no', 'la tarjeta de video'))]
            self.datos.setText('<table cellspacing="0">%s</table>' % ''.join(
                '<tr><td style="color:%s;padding:2px 16px 2px 0">%s</td><td>%s</td></tr>'
                % (SUAVE, a, b.replace('&', '&amp;').replace('<', '&lt;')) for a, b in filas if b))
            self.datos.adjustSize()
            self.datos.move(14, 14)

    def _pintar_todo(self):
        ruta = self.actual()
        nombre = os.path.basename(ruta) if ruta else ''
        self.txt_nombre.poner(nombre)
        self.titulo.emit(nombre)
        con = bool(ruta and self.likes and self.likes.tiene(ruta))

        def poner(b, ic, ayuda):
            b.setIcon(ic)
            b.setToolTip(ayuda)
            b.setAccessibleName(ayuda)
        poner(self.b_like, self.ic_like[con], 'Quitar me gusta  (W)' if con else 'Me gusta  (W)')
        poner(self.b_pre, self.ic_play[self.pausado], 'Reproducir  (Espacio)' if self.pausado else 'Pausa  (Espacio)')
        mudo = self.mudo or not self.vol
        poner(self.b_vol, self.ic_vol[mudo], 'Activar sonido  (M)' if self.mudo else 'Silenciar  (M)')
        poner(self.b_ful, self.ic_ful[self.full],
              'Salir de pantalla completa  (F)' if self.full else 'Pantalla completa  (F)')
        poner(self.b_max, icono('restaurar' if self.completa else 'maximizar'),
              'Restaurar' if self.completa else 'Maximizar')
        self.b_sub.setIcon(self.ic_sub[self.subs and any(t.get('selected') for t in self._de('sub'))])
        self.b_vel.setText(por(self.vel))
        puesta = abs(self.vel - 1) > .001
        if self.b_vel.property('puesta') != puesta:
            self.b_vel.setProperty('puesta', puesta)
            self.b_vel.style().unpolish(self.b_vel)
            self.b_vel.style().polish(self.b_vel)
        if not self.d_vol.isSliderDown():
            self.d_vol.setValue(0 if self.mudo else self.vol)
        for b in (self.b_ant, self.b_sig):
            b.setEnabled(len(self.rutas) > 1)
        for b in (self.b_like, self.b_comp):
            b.setEnabled(ruta is not None)
        for b in (self.b_pre, self.b_cap, self.b_sub, self.b_aud):
            b.setEnabled(ruta is not None and not self.error)
        self.b_play.setVisible(ruta is not None and self.pausado and not self.error)
        if ruta is None:
            self.vacio.setText('No quedan videos en esta carpeta.' if self.carpeta else
                               'Arrastra un video o una carpeta aqu\u00ed, o presiona Ctrl+O para elegirlo.')
        elif self.error:
            self.vacio.setText(self.error)
        self.vacio.setVisible(ruta is None or bool(self.error))
        marcados = len(self.con_like())
        self.b_fav.setText('Favoritos  %d' % marcados if marcados else 'Favoritos')
        self.tira.viewport().update()
        self._ubicar_flotantes()
        self._pintar_info()
        self._pintar_tiempo()
        self._no_dormir()

    # ---- pantalla completa

    def poner_modo(self, grande, full):
        """grande = maximizada o pantalla completa: la barra flota y se esconde."""
        cambia_full, self.full = full != self.full, full
        if grande != self.completa:
            self.poner_completa(grande)
        else:
            if grande and cambia_full:
                self._acomodar_barra()
            self._pintar_todo()

    def poner_completa(self, si):
        self.completa = si
        if si:
            self.tira_antes = not self.tira.isHidden()
            self.tira.hide()
        else:
            self.tira.setVisible(self.tira_antes)
            QTimer.singleShot(0, self._mover_tira)
        self._acomodar_barra()
        self._pintar_todo()

    def _acomodar_barra(self):
        """En pantalla completa no hay barra ni botones; en ventana va fija abajo."""
        flota = self.completa
        caja = self.layout()
        caja.removeWidget(self.barra)
        if flota:
            self._ubicar_barra()
            self.mouse, self.quieto = QCursor.pos(), 0
            self.reloj_mouse.start()
        else:
            self.reloj_mouse.stop()
            caja.addWidget(self.barra)
        self._ver_barra(not flota)

    def _ver_barra(self, si):
        flota = self.completa
        si = si and not flota
        self.barra.setVisible(si)
        if si:
            self.barra.raise_()
            self.lienzo.setCursor(Qt.ArrowCursor)
        else:
            self.previa.hide()
        self.p['sub-pos'] = 86 if si and flota else 100     # los .srt suben para no quedar tapados
        self._ubicar_aviso()

    def _ubicar_barra(self):
        alto = self.barra.sizeHint().height()
        self.barra.setGeometry(0, self.height() - alto, self.width(), alto)

    def _mirar_mouse(self):
        """En pantalla completa el puntero se esconde si el mouse esta quieto."""
        ahora = QCursor.pos()
        movio, self.mouse = ahora != self.mouse, ahora
        self.quieto = 0 if movio else self.quieto + 1
        if self.menu is not None or QApplication.activeModalWidget() is not None \
                or self.d_vol.isSliderDown() or self.riel.mueve:
            return
        escondido = self.quieto >= 14
        self.lienzo.setCursor(Qt.BlankCursor if escondido else Qt.ArrowCursor)

    def salir_completa(self):
        if self.full:
            self.pantalla_completa.emit(False)

    # ---- eventos

    def event(self, e):
        if e.type() == QEvent.WindowActivate and self.carpeta:
            self.reloj_carpeta.start()
        return super().event(e)

    def resizeEvent(self, e):
        super().resizeEvent(e)
        self.d_vol.setVisible(self.width() >= 920)
        if self.completa and self.tira.isHidden():
            self._ubicar_barra()
        QTimer.singleShot(0, self._ubicar_flotantes)

    def dragEnterEvent(self, e):
        if any(u.isLocalFile() for u in e.mimeData().urls()):
            e.acceptProposedAction()

    def dropEvent(self, e):
        for u in e.mimeData().urls():
            if u.isLocalFile():
                ruta = u.toLocalFile()
                self.cargar_sub(ruta) if extension(ruta) in EXT_SUB else self.abrir(ruta)
                break

    def cerrar(self):
        self._recordar()
        self.pausado, self.cargado = True, False
        self._no_dormir()
        self.reloj_mouse.stop()
        for x in (self.modelo.sacador, self.previo):
            if x.isRunning():
                x.cerrar()
        self.lienzo.cerrar()
        if self.copiador:
            self.copiador.cancelar = True
            self.copiador.wait()


class Ventana(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowIcon(QIcon(QPixmap.fromImage(imagen_app(256))))
        self.setMinimumSize(800, 460)
        self.rep = ReproductorWidget()
        self.setCentralWidget(self.rep)
        self.rep.titulo.connect(self._titulo)
        self.rep.pantalla_completa.connect(self._completa)
        self.rep.mando.connect(self._mando)
        self.cubre, self.antes, self.ultimo_cambio = False, None, 0.0
        self.ajustes = QSettings('Tanu', 'Reproductor')
        libre = self.screen().availableGeometry()
        self.resize(min(1180, libre.width() - 40), min(780, libre.height() - 60))
        if self.ajustes.value('ventana'):
            self.restoreGeometry(self.ajustes.value('ventana'))
        if self.windowState() & (Qt.WindowMaximized | Qt.WindowFullScreen):     # parte como ventana
            self.setWindowState(Qt.WindowNoState)
        g = self.geometry()
        dentro = libre.adjusted(0, 30, 0, 0)        # que la barra de titulo quede a la vista
        if not self.windowState() & (Qt.WindowMaximized | Qt.WindowFullScreen) and not dentro.contains(g):
            ancho, alto = min(g.width(), dentro.width()), min(g.height(), dentro.height())
            self.setGeometry(dentro.x() + (dentro.width() - ancho) // 2, dentro.y() + (dentro.height() - alto) // 2,
                             ancho, alto)
        if not self.ajustes.value('miniaturas', True, type=bool):
            self.rep.alternar_tira()
        self.rep.auto = self.ajustes.value('siguiente', True, type=bool)
        self.rep.poner_volumen(self.ajustes.value('volumen', 100, type=int))
        self._titulo('')
        self.rep.setFocus()

    def _titulo(self, nombre):
        self.setWindowTitle('%s - %s' % (nombre, NOMBRE) if nombre else NOMBRE)

    def _completa(self, si):
        if si is None:
            si = not self.cubre
        # un cambio a la vez: Windows se enreda si llegan dos seguidos
        if si == self.cubre or time.monotonic() - self.ultimo_cambio < .5:
            return
        self.ultimo_cambio = time.monotonic()
        self.cubre = si
        if sys.platform == 'win32':
            self._cubrir(si)
        else:
            self.showFullScreen() if si else self.showNormal()
        QTimer.singleShot(0, self._sincronizar)

    def _cubrir(self, si):
        """Pantalla completa propia: sin marco y un pixel mas alta que el monitor. Si calza justo, Windows
        trata el OpenGL como pantalla exclusiva y la imagen se queda pegada."""
        import ctypes
        from ctypes import wintypes

        class Lugar(ctypes.Structure):
            _fields_ = [('largo', wintypes.UINT), ('flags', wintypes.UINT), ('mostrar', wintypes.UINT),
                        ('minimo', wintypes.POINT), ('maximo', wintypes.POINT), ('normal', wintypes.RECT)]

        class Monitor(ctypes.Structure):
            _fields_ = [('largo', wintypes.DWORD), ('entero', wintypes.RECT), ('libre', wintypes.RECT),
                        ('flags', wintypes.DWORD)]
        u, h = ctypes.WinDLL('user32'), wintypes.HWND(int(self.winId()))
        u.GetWindowLongPtrW.argtypes, u.GetWindowLongPtrW.restype = [wintypes.HWND, ctypes.c_int], ctypes.c_ssize_t
        u.SetWindowLongPtrW.argtypes = [wintypes.HWND, ctypes.c_int, ctypes.c_ssize_t]
        u.SetWindowLongPtrW.restype = ctypes.c_ssize_t
        u.SetWindowPos.argtypes = [wintypes.HWND, wintypes.HWND] + [ctypes.c_int] * 4 + [wintypes.UINT]
        u.ShowWindow.argtypes = [wintypes.HWND, ctypes.c_int]
        u.GetWindowPlacement.argtypes = u.SetWindowPlacement.argtypes = [wintypes.HWND, ctypes.c_void_p]
        u.MonitorFromWindow.argtypes, u.MonitorFromWindow.restype = [wintypes.HWND, wintypes.DWORD], wintypes.HMONITOR
        u.GetMonitorInfoW.argtypes = [wintypes.HMONITOR, ctypes.c_void_p]
        if si:
            lugar = Lugar(largo=ctypes.sizeof(Lugar))
            u.GetWindowPlacement(h, ctypes.byref(lugar))
            estilo = u.GetWindowLongPtrW(h, -16)
            self.antes = lugar, estilo
            monitor = Monitor(largo=ctypes.sizeof(Monitor))
            u.GetMonitorInfoW(u.MonitorFromWindow(h, 2), ctypes.byref(monitor))
            if estilo & 0x01000000:                 # estaba maximizada
                u.ShowWindow(h, 9)
            # fuera la barra de titulo, el borde de estirar y la marca de maximizada
            u.SetWindowLongPtrW(h, -16, u.GetWindowLongPtrW(h, -16) & ~(0x00C00000 | 0x00040000 | 0x01000000))
            m = monitor.entero
            u.SetWindowPos(h, None, m.left, m.top, m.right - m.left, m.bottom - m.top + 1, 0x0220)
        else:
            lugar, estilo = self.antes
            u.SetWindowLongPtrW(h, -16, estilo & ~0x01000000)
            lugar.mostrar = 1                       # salir siempre a ventana normal, no a maximizada
            u.SetWindowPlacement(h, ctypes.byref(lugar))
            u.SetWindowPos(h, None, 0, 0, 0, 0, 0x0237)     # sin mover, solo rehacer el marco

    def _mando(self, cual):
        if cual == 'cerrar':
            self.close()
        elif cual == 'min':
            self.setWindowState(self.windowState() | Qt.WindowMinimized)
        else:
            self._completa(None)

    def _sincronizar(self):
        if self.isMinimized():
            return
        if self.isMaximized() and not self.cubre:       # maximizar = pantalla completa
            self._completa(True)
            if not self.cubre:
                QTimer.singleShot(600, self._sincronizar)
        self.rep.poner_modo(self.cubre, self.cubre)

    def recibir(self, ruta):
        """Llego otro video desde el Explorador o desde el visor de fotos."""
        if self.isMinimized():
            self.setWindowState(self.windowState() & ~Qt.WindowMinimized)
        self.raise_()
        self.activateWindow()
        if ruta:
            self.rep.abrir(ruta)

    def changeEvent(self, e):
        super().changeEvent(e)
        if e.type() == QEvent.WindowStateChange:
            QTimer.singleShot(0, self._sincronizar)     # despues, cuando Windows ya termino

    def closeEvent(self, e):
        r = self.rep
        if not self.cubre:
            self.ajustes.setValue('ventana', self.saveGeometry())
        self.ajustes.setValue('miniaturas', r.tira_antes if r.completa else not r.tira.isHidden())
        self.ajustes.setValue('siguiente', r.auto)
        self.ajustes.setValue('volumen', r.vol)
        r.cerrar()
        super().closeEvent(e)


# ---------------------------------------------------------------- registro en Windows

PROGID = 'ReproductorTanu.Video'


def registrar():
    """Lo agrega a "Abrir con", solo para este usuario, y deja la orden que usa el visor de fotos."""
    import ctypes
    import winreg
    ico = os.path.join(AQUI, 'reproductor.ico')
    if not imagen_app(256).save(ico, 'ICO'):
        raise OSError('no se pudo crear reproductor.ico')
    pythonw = os.path.join(os.path.dirname(sys.executable), 'pythonw.exe')
    orden = '"%s" "%s" "%%1"' % (pythonw, os.path.abspath(__file__))

    def poner(sub, nombre, valor):
        with winreg.CreateKeyEx(winreg.HKEY_CURRENT_USER, sub, 0, winreg.KEY_SET_VALUE) as k:
            winreg.SetValueEx(k, nombre, 0, winreg.REG_SZ, valor)

    base = 'Software\\Classes\\' + PROGID
    poner(base, '', 'Video')
    poner(base, 'FriendlyTypeName', 'Video')
    poner(base + '\\Application', 'ApplicationName', NOMBRE)
    poner(base + '\\Application', 'ApplicationIcon', ico)
    poner(base + '\\DefaultIcon', '', ico)
    poner(base + '\\shell\\open', 'FriendlyAppName', NOMBRE)
    poner(base + '\\shell\\open\\command', '', orden)
    cap = 'Software\\ReproductorTanu\\Capabilities'
    poner(cap, 'ApplicationName', NOMBRE)
    poner(cap, 'ApplicationIcon', ico)
    poner(cap, 'ApplicationDescription', 'Reproductor de video con mpv y favoritos')
    for e in sorted(EXT_VIDEO):
        poner(cap + '\\FileAssociations', e, PROGID)
        poner('Software\\Classes\\%s\\OpenWithProgids' % e, PROGID, '')
    poner('Software\\RegisteredApplications', 'ReproductorTanu', cap)
    poner('Software\\ReproductorTanu', 'Comando', orden)
    ctypes.windll.shell32.SHChangeNotify(0x08000000, 0, None, None)


def quitar():
    import ctypes
    import winreg

    def borrar(sub):
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, sub, 0, winreg.KEY_ALL_ACCESS) as k:
                while True:
                    try:
                        borrar(sub + '\\' + winreg.EnumKey(k, 0))
                    except OSError:
                        break
            winreg.DeleteKey(winreg.HKEY_CURRENT_USER, sub)
        except FileNotFoundError:
            pass

    def borrar_valor(sub, nombre):
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, sub, 0, winreg.KEY_SET_VALUE) as k:
                winreg.DeleteValue(k, nombre)
        except FileNotFoundError:
            pass

    borrar('Software\\Classes\\' + PROGID)
    borrar('Software\\ReproductorTanu')
    borrar_valor('Software\\RegisteredApplications', 'ReproductorTanu')
    for e in EXT_VIDEO:
        borrar_valor('Software\\Classes\\%s\\OpenWithProgids' % e, PROGID)
    ctypes.windll.shell32.SHChangeNotify(0x08000000, 0, None, None)


# ---------------------------------------------------------------- una sola ventana

CANAL = 'TanuReproductor-' + re.sub(r'\W', '', os.environ.get('USERNAME') or os.environ.get('USER') or '')


def entregar(ruta):
    """Si ya hay un reproductor abierto, le pasa el video. Devuelve True si lo recibio."""
    s = QLocalSocket()
    s.connectToServer(CANAL)
    if not s.waitForConnected(400):
        return False
    if sys.platform == 'win32':
        import ctypes
        ctypes.windll.user32.AllowSetForegroundWindow(-1)
    s.write(QByteArray((json.dumps(ruta) + '\n').encode()))
    s.waitForBytesWritten(1000)
    bien = s.waitForReadyRead(3000)     # el otro responde cuando lo tomo
    s.disconnectFromServer()
    return bien


def escuchar(ventana):
    servidor = QLocalServer(ventana)
    QLocalServer.removeServer(CANAL)
    servidor.listen(CANAL)

    def llego():
        s = servidor.nextPendingConnection()

        def leer():
            if s.canReadLine():
                try:
                    ruta = json.loads(bytes(s.readLine()).decode())
                except ValueError:
                    return
                s.write(QByteArray(b'ok\n'))
                s.flush()
                QTimer.singleShot(0, lambda: ventana.recibir(ruta))
        s.readyRead.connect(leer)
        s.disconnected.connect(s.deleteLater)
        leer()
    servidor.newConnection.connect(llego)
    return servidor

# ---------------------------------------------------------------- Roboto (licencia abierta OFL), comprimida


ROBOTO = {
    'light': '''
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''',
    'regular': '''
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''',
    'bold': '''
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
7SGxGuB+5DjbW4ThHLsbdm3Q/wF3Ixn+''',
}


def anotar_error(tipo, valor, pila):
    """Con pythonw no hay consola: el error queda en error.txt."""
    texto = ''.join(traceback.format_exception(tipo, valor, pila))
    try:
        with open(os.path.join(AQUI, 'error.txt'), 'a', encoding='utf-8') as f:
            f.write(time.strftime('%Y-%m-%d %H:%M:%S\n') + texto + '\n')
    except OSError:
        pass
    if sys.stderr:
        sys.stderr.write(texto)


def probar(app):
    """El instalador abre el reproductor un momento, para saber que funciona en este PC."""
    fallas = []
    sys.excepthook = lambda *e: (fallas.append(e), anotar_error(*e))
    v = Ventana()
    v.show()
    bien = []

    def revisar():
        bien.append(v.rep.lienzo.contexto is not None and not fallas)
        print('  Motor:', v.rep.lienzo._get('mpv-version'), '| video en la ventana:', 'si' if bien[0] else 'NO')
        v.close()

    QTimer.singleShot(2000, revisar)
    app.exec()
    return 0 if bien and bien[0] else 1


def main():
    if '--registrar' in sys.argv or '--quitar' in sys.argv:
        app = QApplication(sys.argv[:1])
        registrar() if '--registrar' in sys.argv else quitar()
        return 0
    if sys.platform == 'win32':
        import ctypes
        ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID('Tanu.Reproductor')
    sys.excepthook = anotar_error
    app = QApplication(sys.argv)
    app.setApplicationName(NOMBRE)
    app.styleHints().setColorScheme(Qt.ColorScheme.Dark)
    if '--probar' in sys.argv:
        return probar(app)
    args = [os.path.abspath(a) for a in sys.argv[1:] if not a.startswith('--')]
    if entregar(args[0] if args else ''):
        return 0
    try:
        v = Ventana()
    except Exception as e:
        anotar_error(*sys.exc_info())
        QMessageBox.critical(None, NOMBRE, 'No se pudo abrir el reproductor. Vuelve a abrir el instalador y elige '
                             'Actualizar.\nEl detalle queda en %s\n\n%s'
                             % (os.path.join(AQUI, 'error.txt'), str(e)[:300]))
        return 1
    v.servidor = escuchar(v)
    v.show()
    if args:
        v.rep.abrir(args[0])
    QTimer.singleShot(4000, lambda: v.rep.buscar_update(False))
    return app.exec()


if __name__ == '__main__':
    sys.exit(main())
#PYEND
