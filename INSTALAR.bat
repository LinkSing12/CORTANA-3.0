@echo off
REM ============================================================
REM  INSTALADOR UNICO DE ECO  (un solo doble clic)
REM
REM  Instala Python, Ollama (+ el modelo), Tesseract-OCR, el motor
REM  de IA (llama.cpp), el entorno virtual, las dependencias de
REM  Python, la voz de Piper, el detector local "eco" (Vosk), y deja
REM  Eco arrancando sola con Windows.
REM
REM  USO: tras formatear/instalar Windows, pon esta carpeta donde
REM  quieras y hazle doble clic a este archivo. Nada mas.
REM
REM  (Este .bat lleva dentro su propio script de PowerShell, en la parte
REM  de abajo; se ejecuta solo. No lo edites a mano si no sabes PowerShell.)
REM ============================================================

cd /d "%~dp0"

REM --- Se necesita administrador para registrar el inicio automatico.
REM     Si no lo somos, se relanza este mismo .bat pidiendo permiso. ---
net session >nul 2>&1
if errorlevel 1 (
    echo Pidiendo permiso de administrador...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

set "ECO_DIR=%~dp0"

echo Instalando todo lo que Eco necesita...
echo Esto puede tardar varios minutos (se descargan varios GB).
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command "$t = Get-Content -LiteralPath '%~f0' -Raw; $m = '#PS' + 'START#'; Invoke-Expression $t.Substring($t.IndexOf($m) + $m.Length)"

echo.
echo ============================================================
echo  Si no viste errores en rojo arriba, quedo todo listo.
echo  Eco se abrira sola la proxima vez que inicies sesion
echo  (o reinicia ahora para probarlo).
echo ============================================================
pause
exit /b

#PSSTART#
# =====================================================================
#  Parte PowerShell del instalador (la ejecuta el .bat de arriba).
# =====================================================================
$ErrorActionPreference = "Stop"

$proyecto = $env:ECO_DIR
if (-not $proyecto) { $proyecto = (Get-Location).Path }
$proyecto = $proyecto.TrimEnd('\')
Set-Location $proyecto

# AJUSTA esto si tu core/brain.py usa un modelo distinto a este.
$MODELO_OLLAMA = "qwen2.5:7b"

function Actualizar-Path {
    # Winget actualiza el PATH del REGISTRO, pero esta sesion ya cargo su
    # copia al abrirse. Sin esto, "python" u "ollama" recien instalados no
    # se encontrarian hasta cerrar y volver a abrir la terminal.
    $machine = [System.Environment]::GetEnvironmentVariable("Path", "Machine")
    $user = [System.Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = "$machine;$user"
}

function Comando-Existe($nombre) {
    return [bool](Get-Command $nombre -ErrorAction SilentlyContinue)
}

function Instalar-Winget($id) {
    winget install --id $id -e --accept-package-agreements --accept-source-agreements
    Actualizar-Path
}

function Instalar-MotorIA {
    # Motor de IA: llama.cpp oficial, build para NVIDIA (CUDA 12.4).
    # Comprueba la huella SHA-256 de cada archivo antes de usarlo.
    $destino = Join-Path $proyecto "engines\llama.cpp"
    $descargas = Join-Path $proyecto "engines\_descargas"

    $archivos = @(
        @{ url = "https://github.com/ggml-org/llama.cpp/releases/download/b12387/llama-b12387-bin-win-cuda-12.4-x64.zip"; sha = "939c94e827c8bc74e2841c5b05643cf35a81b46ec01c6fb0d2732ed41970c2e7" },
        @{ url = "https://github.com/ggml-org/llama.cpp/releases/download/b12387/cudart-llama-bin-win-cuda-12.4-x64.zip"; sha = "8c79a9b226de4b3cacfd1f83d24f962d0773be79f1e7b75c6af4ded7e32ae1d6" }
    )

    if (Test-Path (Join-Path $destino "llama-server.exe")) {
        Write-Host "El motor de IA ya esta instalado."
        return
    }

    New-Item -ItemType Directory -Force -Path $destino, $descargas | Out-Null

    foreach ($archivo in $archivos) {
        $zip = Join-Path $descargas ([IO.Path]::GetFileName($archivo.url))
        Write-Host "Descargando $([IO.Path]::GetFileName($zip))..."
        & curl.exe -sSL --fail -o $zip $archivo.url
        if ($LASTEXITCODE -ne 0) { throw "No pude descargar $($archivo.url)" }

        $huella = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
        if ($huella -ne $archivo.sha) {
            Remove-Item $zip
            throw "La huella de $zip no coincide: el archivo no es el esperado."
        }
        Expand-Archive -Path $zip -DestinationPath $destino -Force
    }

    Remove-Item $descargas -Recurse -Force

    # En algunas CPUs las variantes del motor para instrucciones mas nuevas
    # se cierran con "instruccion ilegal". Se deja solo la de AVX2 (haswell),
    # que funciona en cualquier CPU de los ultimos 10 anos.
    $apartadas = Join-Path $destino "cpu_variantes_no_usadas"
    New-Item -ItemType Directory -Force -Path $apartadas | Out-Null
    Get-ChildItem $destino -Filter "ggml-cpu-*.dll" |
        Where-Object { $_.Name -ne "ggml-cpu-haswell.dll" } |
        Move-Item -Destination $apartadas -Force

    Write-Host "Motor de IA instalado en $destino"
}

function Instalar-InicioAutomatico {
    # Registra la Tarea Programada para que Eco arranque sola (como
    # administrador) al iniciar sesion. Ya venimos como admin desde el .bat.
    $nombreTarea = "Eco - Inicio automatico"
    Unregister-ScheduledTask -TaskName "Cortana - Inicio automatico" -Confirm:$false -ErrorAction SilentlyContinue

    $bat = Join-Path $proyecto "iniciar_eco.bat"
    if (-not (Test-Path $bat)) {
        Write-Host "No encontre iniciar_eco.bat; me salto el inicio automatico." -ForegroundColor Yellow
        return
    }

    $accion = New-ScheduledTaskAction -Execute $bat -WorkingDirectory $proyecto
    $disparador = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
    $config = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -StartWhenAvailable `
        -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    $usuario = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $principal = New-ScheduledTaskPrincipal -UserId $usuario -LogonType Interactive -RunLevel Highest

    Register-ScheduledTask -TaskName $nombreTarea `
        -Action $accion -Trigger $disparador -Settings $config -Principal $principal -Force | Out-Null
    Write-Host "Inicio automatico registrado."
}

Write-Host "=== 1/7: Verificando winget ===" -ForegroundColor Cyan
if (-not (Comando-Existe "winget")) {
    Write-Host "No encontre winget. Actualiza 'App Installer' desde la Microsoft Store e intenta de nuevo." -ForegroundColor Red
    return
}

Write-Host "`n=== 2/7: Python ===" -ForegroundColor Cyan
if (Comando-Existe "python") {
    Write-Host "Python ya esta instalado: $(python --version)"
} else {
    Write-Host "Instalando Python 3.12 con winget..."
    Instalar-Winget "Python.Python.3.12"
}
if (-not (Comando-Existe "python")) {
    Write-Host "Python se instalo pero esta sesion todavia no lo ve en el PATH." -ForegroundColor Yellow
    Write-Host "Cierra esta ventana, abre de nuevo este instalador y listo." -ForegroundColor Yellow
    return
}

Write-Host "`n=== 3/7: Ollama y el modelo $MODELO_OLLAMA ===" -ForegroundColor Cyan
if (Comando-Existe "ollama") {
    Write-Host "Ollama ya esta instalado."
} else {
    Write-Host "Instalando Ollama con winget..."
    Instalar-Winget "Ollama.Ollama"
    Start-Sleep -Seconds 3
}
if (Comando-Existe "ollama") {
    Write-Host "Descargando el modelo $MODELO_OLLAMA (puede tardar varios minutos, son varios GB)..."
    try {
        & ollama pull $MODELO_OLLAMA
    } catch {
        Write-Host "Ollama no respondio de una. Arrancando el servicio e intentando de nuevo..."
        Start-Process "ollama" -ArgumentList "serve" -WindowStyle Hidden
        Start-Sleep -Seconds 5
        & ollama pull $MODELO_OLLAMA
    }
} else {
    Write-Host "No pude confirmar que 'ollama' quedo en el PATH. Corre a mano luego: ollama pull $MODELO_OLLAMA" -ForegroundColor Yellow
}

# Ollama solo se usa para bajar el modelo; Eco lo corre con llama.cpp.
Write-Host "Instalando el motor de IA (llama.cpp)..."
Instalar-MotorIA

Write-Host "`n=== 4/7: Tesseract-OCR (para el boton Jugar de Riot Client) ===" -ForegroundColor Cyan
if (Comando-Existe "tesseract") {
    Write-Host "Tesseract ya esta instalado."
} else {
    Instalar-Winget "UB-Mannheim.TesseractOCR"
}

Write-Host "`n=== 5/7: Entorno virtual y dependencias de Python ===" -ForegroundColor Cyan
if (-not (Test-Path ".venv")) {
    python -m venv .venv
}
& ".venv\Scripts\python.exe" -m pip install --upgrade pip
& ".venv\Scripts\python.exe" -m pip install -r requirements.txt

Write-Host "`n=== 6/7: Voz de Piper (opcional, en espanol) y detector local 'eco' (Vosk) ===" -ForegroundColor Cyan
$carpetaVoz = "data\piper_voice"
$modeloVoz = "$carpetaVoz\es_ES-davefx-medium.onnx"
if (Test-Path $modeloVoz) {
    Write-Host "La voz de Piper ya estaba descargada."
} else {
    New-Item -ItemType Directory -Force -Path $carpetaVoz | Out-Null
    $base = "https://huggingface.co/rhasspy/piper-voices/resolve/main/es/es_ES/davefx/medium"
    try {
        Invoke-WebRequest -Uri "$base/es_ES-davefx-medium.onnx" -OutFile $modeloVoz
        Invoke-WebRequest -Uri "$base/es_ES-davefx-medium.onnx.json" -OutFile "$modeloVoz.json"
        Write-Host "Voz de Piper descargada."
    } catch {
        Write-Host "No pude descargar la voz de Piper (sin internet, o el enlace cambio)." -ForegroundColor Yellow
        Write-Host "No pasa nada: Eco habla con la voz clasica de Windows mientras tanto." -ForegroundColor Yellow
    }
}

$carpetaVosk = "data\vosk_model"
if (-not (Test-Path $carpetaVosk)) {
    try {
        $zipVosk = Join-Path $env:TEMP "vosk-model-small-es-0.42.zip"
        & curl.exe -sSL --fail -o $zipVosk "https://huggingface.co/rhasspy/vosk-models/resolve/main/es/vosk-model-small-es-0.42.zip"
        $huellaVosk = (Get-FileHash $zipVosk -Algorithm SHA256).Hash.ToLower()
        if ($huellaVosk -ne "09b239888f633ef2f0b4e09736e3d9936acfd810bc65d53fad45261762c6511f") {
            throw "La huella del modelo de Vosk no coincide."
        }
        $tmpVosk = Join-Path $env:TEMP "vosk_model_extraido"
        Expand-Archive -Path $zipVosk -DestinationPath $tmpVosk -Force
        Move-Item (Join-Path $tmpVosk "vosk-model-small-es-0.42") $carpetaVosk
        Remove-Item $zipVosk, $tmpVosk -Recurse -Force
        Write-Host "Detector local de 'eco' instalado."
    } catch {
        Write-Host "No pude instalar el detector local de 'eco': $_" -ForegroundColor Yellow
    }
}

Write-Host "`n=== 7/7: Inicio automatico con Windows ===" -ForegroundColor Cyan
Instalar-InicioAutomatico

Write-Host "`n!Listo! Todo instalado." -ForegroundColor Green
Write-Host "Para arrancar Eco ahora mismo sin reiniciar: .\iniciar_eco.bat"
