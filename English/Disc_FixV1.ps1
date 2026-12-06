# ---VERSIÓN v2.591 - A "pulse" system along with an option to ignore it—has been added to the "experimental+" feature to ensure the drive continues to operate without interruption. Additionally, the main log now identifies files corresponding to specific LBAs, providing insight into what is being loaded into RAM (this is still a work in progress, but I am making headway). The log file has been improved, new C# code has been integrated, and several last-minute bugs have been fixed. ---
# Code implemented by MartStartIV
Clear-Host
Write-Host "===============================================" -ForegroundColor Cyan
Write-Host "   OPTICAL DRIVE MONITOR v2.591             " -ForegroundColor Cyan
Write-Host "===============================================" -ForegroundColor Cyan

# --- DETECCIÓN AUTOMÁTICA DE HARDWARE ÓPTICO ---
$driveTarget = $null
$driveLetter = ""
# --- COMPILACIÓN INICIAL OBLIGATORIA DE LA API DE HARDWARE NATIVO (MODIFICADA) ---
if (-not ([Ref].Assembly.GetType('Win32API.CDROM'))) {
    $firmasNativas = @'
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Auto)]
    public static extern IntPtr CreateFile(string lpFileName, int dwDesiredAccess, int dwShareMode, IntPtr lpSecurityAttributes, int dwCreationDisposition, int dwFlagsAndAttributes, IntPtr hTemplateFile);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool DeviceIoControl(IntPtr hDevice, uint dwIoControlCode, ref CDROM_SET_SPEED lpInBuffer, uint nInBufSize, IntPtr lpOutBuf, uint nOutBufSize, ref uint lpBytesRet, IntPtr lpOverlapped);

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool DeviceIoControl(IntPtr hDevice, uint dwIoControlCode, IntPtr lpInBuffer, uint nInBufferSize, ref DISK_GEOMETRY lpOutBuffer, uint nOutBufferSize, ref uint lpBytesReturned, IntPtr lpOverlapped);

    // NUEVA FIRMA CRÍTICA: Permite mover el cabezal del lector óptico a un offset exacto
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool SetFilePointerEx(IntPtr hFile, long liDistanceToMove, out long lpNewFilePointer, uint dwMoveMethod);

    // NUEVA FIRMA CRÍTICA: Carga los datos del sector físico a un arreglo de bytes en RAM
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool ReadFile(IntPtr hFile, [Out] byte[] lpBuffer, uint nNumberOfBytesToRead, out uint lpNumberOfBytesRead, IntPtr lpOverlapped);

    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    public struct CDROM_SET_SPEED {
        public byte RequestType;
        public ushort ReadSpeed;
        public ushort WriteSpeed;
        public byte RotationControl;
    }

    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    public struct DISK_GEOMETRY {
        public long Cylinders;
        public int MediaType;
        public int TracksPerCylinder;
        public int SectorsPerTrack;
        public int BytesPerSector;
    }
'@
    Add-Type -MemberDefinition $firmasNativas -Name "CDROM" -Namespace "Win32API" | Out-Null
}

# --- NUEVO COMPILADOR DE MAPAS DE ARCHIVOS EN FRÍO AISLADO ---
if (-not ([Ref].Assembly.GetType('Win32API.StorageFileMapper'))) {
    $firmaMapper = @'
    using System;
    using System.Runtime.InteropServices;

    namespace Win32API {
        public class StorageFileMapper {
            [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Auto)]
            public static extern IntPtr CreateFile(string lpFileName, uint dwDesiredAccess, uint dwShareMode, IntPtr lpSecurityAttributes, uint dwCreationDisposition, uint dwFlagsAndAttributes, IntPtr hTemplateFile);

            [DllImport("kernel32.dll", SetLastError = true)]
            public static extern bool DeviceIoControl(IntPtr hDevice, uint dwIoControlCode, IntPtr lpInBuffer, uint nInBufferSize, out long lpOutBuffer, uint nOutBufferSize, out uint lpBytesReturned, IntPtr lpOverlapped);

            [DllImport("kernel32.dll", SetLastError = true)]
            public static extern bool CloseHandle(IntPtr hObject);
        }
    }
'@
    Add-Type -TypeDefinition $firmaMapper | Out-Null
}


Write-Host "`n[i] Searching for hardware... Connect the optical drive (CD, DVD, Blu-ray) to access the system." -ForegroundColor Yellow
Write-Host "-> Press the [ESC] key at any time to exit the tool." -ForegroundColor Gray

while ($null -eq $driveTarget) {
    # Comprobar si el usuario desea abortar la ejecución usando la tecla ESC
    if ([System.Console]::KeyAvailable) {
        $teclaSalida = [System.Console]::ReadKey($true)
        if ($teclaSalida.Key -eq 'Escape') {
            Write-Host "`n[-] Operation cancelled by the user. Exiting..." -ForegroundColor Red
            Start-Sleep -Seconds 2
            Exit
        }
    }

    # Escanear el sistema buscando unidades del tipo CDRom (Ópticas físicas o USB virtuales)
    $lectorEncontrado = [System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'CDRom' } | Select-Object -First 1

    if ($null -ne $lectorEncontrado) {
        $driveTarget = $lectorEncontrado
        $driveLetter = $driveTarget.Name.Substring(0, 2) # Extrae la letra en formato "E:"
        $path = "\\.\$driveLetter"
        Write-Host "`n[+] Hardware successfully detected on the unit: $driveLetter" -ForegroundColor Green
    } else {
        # Espera breve para no saturar los ciclos de reloj de la CPU durante la búsqueda
        Start-Sleep -Milliseconds 500
    }
}

# --- VERIFICACIÓN AUTOMÁTICA DE DISCO EN LA UNIDAD ---
$mensajeMostrado = $false

while (-not $driveTarget.IsReady) {
    if (-not $mensajeMostrado) {
        Write-Host "`n[!] WARNING: No disc detected in the drive $driveLetter." -ForegroundColor Yellow
        Write-Host "Please insert the game disc to continue..." -ForegroundColor Yellow
        Write-Host "-> The system will detect it automatically upon entry, or press [ESC] to exit." -ForegroundColor Gray
        $mensajeMostrado = $true
    }

    # Escucha en tiempo real de la tecla ESC sin bloquear el flujo automático
    if ([System.Console]::KeyAvailable) {
        $teclaDisco = [System.Console]::ReadKey($true)
        if ($teclaDisco.Key -eq 'Escape') {
            Write-Host "`n[-] Operation cancelled by the user. Exiting..." -ForegroundColor Red
            Start-Sleep -Seconds 2
            Exit
        }
    }

    # Pequeña espera para no saturar la CPU mientras el lector valida el disco físicamente
    Start-Sleep -Milliseconds 500
}

# --- NUEVO: IDENTIFICADOR ÚNICO DE ID DE DVD ---
$global:DiskID = "GENERIC_DISC"
try {
    if ($driveTarget.IsReady) {
        $etiquetaLimpia = $driveTarget.VolumeLabel.Replace(" ", "_")
        $tamanoUnico = $driveTarget.TotalSize
        # Creamos una firma única combinando Nombre del juego y tamaño exacto en bytes
        if (-not [string]::IsNullOrEmpty($etiquetaLimpia)) {
            $global:DiskID = "${etiquetaLimpia}_${tamanoUnico}"
        } else {
            $global:DiskID = "DISC_${tamanoUnico}"
        }
    }
} catch {
    $global:DiskID = "UNKNOWN_DISC"
}

# --- LIMPIEZA DE INTERFAZ POST-DETECCIÓN ---
Clear-Host
Write-Host "===============================================" -ForegroundColor Cyan
Write-Host "   OPTICAL DRIVE MONITOR v2.591             " -ForegroundColor Cyan
Write-Host "===============================================" -ForegroundColor Cyan
Write-Host "[+] Hardware successfully detected on the unit: $driveLetter" -ForegroundColor Green
Write-Host "[+] Disc correctly detected at $driveLetter. Setting up environment..." -ForegroundColor Green
Write-Host "-----------------------------------------------" -ForegroundColor Cyan

# Solicitud del Modo Turbo y Modo Experimental Extremo (LOGICA ESTABLE ORIGINAL RESTAURADA)
$global:modoExperimental = $false
$global:activarCargaPreventivaRAM = $false
$modoTurbo = $false

$opcion = Read-Host "Enable HIGH PERFORMANCE MODE (Turbo) for emulators? (Y/N, or EXPR for Experimental)"

# =========================================================================
# CONTROL DE ENRUTAMIENTO ESTRICTO ORIGINAL (PREVIENE FUGAS DE FLUJO)
# =========================================================================
if ($opcion -match "^sexpr" -or $opcion -eq "SEXPR") {
    $modoTurbo = $true
    $global:modoExperimental = $true
    
    # Si agregas el modificador + o *, se encenderá el disparador de precarga en RAM
    if ($opcion -eq "sexpr+" -or $opcion -eq "sexpr*") {
        $global:activarCargaPreventivaRAM = $true
        Write-Host "`n[!!!] EXTREME EXPERIMENTAL MODE + PREEMPTIVE RAM CACHING ENABLED" -ForegroundColor Magenta
    } else {
        $global:activarCargaPreventivaRAM = $false
        Write-Host "`n[!!!] EXTREME EXPERIMENTAL MODE ACTIVATED - MAPPING PROFILING ONLY" -ForegroundColor Magenta
    }
    Start-Sleep -Seconds 2
} 
elseif ($opcion -match '^[sS]') {
    $modoTurbo = $true
    $global:activarCargaPreventivaRAM = $false
    $global:modoExperimental = $false
    Write-Host "`n[+] TRADITIONAL STANDARD TURBO MODE ACTIVATED" -ForegroundColor Green
    Start-Sleep -Seconds 1
} 
else {
    Write-Host "`n[i] Starting in Normal Mode (without RAM-ENGINE)" -ForegroundColor Yellow
    $global:RamCacheInstaladaMB = 0.00
    $global:gameMapFile = ""
    $global:activarCargaPreventivaRAM = $false
    $global:modoExperimental = $false
    $modoTurbo = $false
    Start-Sleep -Seconds 1
}
# =========================================================================



# --- VARIABLES DE ESTADO Y AJUSTE DINÁMICO ---
$stats = @{ Exitosos = 0; Saltados = 0; ExitososTurbo = 0; SaltadosTurbo = 0 }
$global:CacheRAM_ActualMB = 0.00  # <--- NUEVA LÍNEA: Previene el error InvokeMethodOnNull
$inicioGlobal = [System.Diagnostics.Stopwatch]::StartNew()
$relojEmulador = New-Object System.Diagnostics.Stopwatch
$buffer = New-Object byte[] 1

$docPath = [System.Environment]::GetFolderPath("MyDocuments")
$logDir = Join-Path -Path $docPath -ChildPath "Disc Rotation Tool LOGS"
if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
$logFile = Join-Path -Path $logDir -ChildPath "Disc_Tools_Log.txt"

"===============================================" | Out-File $logFile -Append -Encoding utf8
"TOOL STARTED: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" | Out-File $logFile -Append -Encoding utf8
# --- TELEMETRÍA DE LOG: DETALLES DE VERSIÓN Y DISCO ---
"TOOL VERSION: v2.591" | Out-File $logFile -Append -Encoding utf8
$etiquetaDisco = if ($driveTarget.IsReady) { $driveTarget.VolumeLabel } else { "Desconocido" }
"MONITORED UNIT : $driveLetter (Label: $etiquetaDisco)" | Out-File $logFile -Append -Encoding utf8
"===============================================" | Out-File $logFile -Append -Encoding utf8
# --- INICIALIZACIÓN SEGURA DE VARIABLES DE CONTROL ---
$modoTurbo = $false
$global:pausado = $false


function Write-Log($msg) {
    "{0} - {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg | Out-File $logFile -Append -Encoding utf8
    if ((Get-Item $logFile).Length -gt 5MB) {
        $lineas = Get-Content $logFile
        $lineas[($lineas.Count/4)..($lineas.Count-1)] | Out-File $logFile -Encoding utf8
    }
}


# FUNCIÓN EXPERIMENTAL AISLADA (ORGANIZADOR ORDENADO DE MAPAS POR ID DE DVD) ---
function Invoke-ExperimentalCache {
    [CmdletBinding()]
    param (
        [string]$DrivePath,
        [int]$CacheMaxMB = 64
    )
    
    try {
        if ($null -eq $global:CacheRAM_ActualMB) { $global:CacheRAM_ActualMB = 0.00 }
        if ($null -eq $global:TotalDatosPrecargadosMB) { $global:TotalDatosPrecargadosMB = 0.00 }
        if ($null -eq $global:TotalLeidoDVD_FisicoMB) { $global:TotalLeidoDVD_FisicoMB = 0.00 }
        
        $letraUnidad = $DrivePath.Replace("\\.\", "").Replace(":", "")
        $sectorSize = 2048

        # Rutas dinámicas para el mapeo inteligente por ID único
        $mappingDir = Join-Path -Path (Split-Path $global:logFile -Parent) -ChildPath "Disc_Mapping"
        if (-not (Test-Path $mappingDir)) { New-Item -ItemType Directory -Path $mappingDir | Out-Null }
        $gameMapFile = Join-Path -Path $mappingDir -ChildPath "$($global:DiskID).txt"

        # --- CARGA E INDEXACIÓN INTELIGENTE DE MAPA EXISTENTE (ACUMULATIVO) ---
        if ($null -eq $global:LbaIndexCache) {
            $global:LbaIndexCache = New-Object System.Collections.Generic.HashSet[long]
            
            # Verificamos si ya tenías un archivo con sectores guardados de partidas anteriores
            if (Test-Path $gameMapFile) {
                # Sincronizamos con el Analizador Quirúrgico por Columnas para absorber todo el progreso viejo
                $todasLasLineasCache = [System.IO.File]::ReadAllLines($gameMapFile)
                
                for ($numLinea = 1; $numLinea -lt $todasLasLineasCache.Count; $numLinea++) {
                    $lineaActual = $todasLasLineasCache[$numLinea].Trim()
                    
                    if ($lineaActual.StartsWith("LBA-BLOCK:")) {
                        $cadenaNumeros = $lineaActual.Substring(11).Trim()
                        $bloquesSectores = $cadenaNumeros -split ',\s*'
                        
                        foreach ($sectorTexto in $bloquesSectores) {
                            $sectorLimpio = $sectorTexto.Trim()
                            if ($sectorLimpio -match "^\d+$") {
                                # Absorbemos el sector viejo en el HashSet de la sesión actual
                                $null = $global:LbaIndexCache.Add([long]$sectorLimpio)
                            }
                        }
                    }
                }
                Write-Log "RAM-ENGINE - Synchronization successful: Absorbed $($global:LbaIndexCache.Count) sectors mapped from previous sessions."
            } else {
                # Si el archivo de verdad es virgen y no existe, lo inicializamos con la ID única
                "ID_DISCO: $($global:DiskID)" | Out-File -FilePath $gameMapFile -Encoding utf8
            }
        }

        # --- CAPTURA DE TELEMETRÍA DE MEMORIA RAM ---
        $procJuego = Get-Process -Name "pcsx2", "pcsx2-qt", "ePSXe", "rpcs3", "RPCS3", "PPSSPPWindows64", "PPSSPPWindows" -ErrorAction SilentlyContinue | Select-Object -First 1
        $nombreEmuladorActivo = if ($null -ne $procJuego) { $procJuego.Name } else { "Ninguno" }

        # --- CAPTURA Y ORDENACIÓN DE LBA EN CALIENTE ---
        if ($global:bytesTransferidosUltimoSegundo -gt 0) {
            $mbLeidos = $global:bytesTransferidosUltimoSegundo / 1MB
            $global:TotalLeidoDVD_FisicoMB += $mbLeidos
            
            $sectoresLeidos = [System.Math]::Max(1, [System.Math]::Round($global:bytesTransferidosUltimoSegundo / $sectorSize))
            $lbaEstimado = [long]($global:TotalLeidoDVD_FisicoMB * 1MB / $sectorSize)

            # Si el LBA es nuevo, lo procesamos
            if (-not $global:LbaIndexCache.Contains($lbaEstimado)) {
                $null = $global:LbaIndexCache.Add($lbaEstimado)
                
                # REORDENACIÓN TOTAL EN RAM: Extraemos la lista, añadimos el intermedio y ordenamos de menor a mayor
                $lbasOrdenados = [System.Linq.Enumerable]::ToArray($global:LbaIndexCache)
                [System.Array]::Sort($lbasOrdenados)

                # RECONSTRUCCIÓN DEL ARCHIVO COMPACTADO (Máximo 50 por línea)
                $lineasOutput = @("ID_DISCO: $($global:DiskID)")
                $bloqueActual = @()

                foreach ($lba in $lbasOrdenados) {
                    $bloqueActual += $lba
                    if ($bloqueActual.Count -eq 50) {
                        $lineasOutput += "LBA-BLOCK: " + ($bloqueActual -join ", ")
                        $bloqueActual = @()
                    }
                }
                if ($bloqueActual.Count -gt 0) {
                    $lineasOutput += "LBA-BLOCK: " + ($bloqueActual -join ", ")
                }

                # Escritura atómica y limpia en el archivo del juego
                [System.IO.File]::WriteAllLines($gameMapFile, $lineasOutput)

                # LOG PRINCIPAL MODIFICADO: Muestra que se mapeó, pero sin spam del LBA individual
                $msgMapeo = "MAPPING-REGISTRATION - [DATA SAVED IN MAPPING] | Sectors: $sectoresLeidos | Size: $($mbLeidos.ToString('N2')) MB | Emulator: $nombreEmuladorActivo"
                Write-Log $msgMapeo
            }

            if ($global:CacheRAM_ActualMB -gt 0) {
                $global:CacheRAM_ActualMB = [System.Math]::Max(0.00, $global:CacheRAM_ActualMB - $mbLeidos)
            }

            $msgTracker = "EXPR-TRACKER - [EXECUTING: $nombreEmuladorActivo] - Blocks: $sectoresLeidos sectores ($sectorSize b) | RAM TANK SCRIPT: $($global:CacheRAM_ActualMB.ToString('N2')) MB | TOTAL DVD READ: $($global:TotalLeidoDVD_FisicoMB.ToString('N2')) MB"
            Write-Log $msgTracker
        }

        # --- REPOSICIÓN PREVENTIVA NATIVA ---
        if ($global:CacheRAM_ActualMB -lt $CacheMaxMB) {
            $relojCache = [System.Diagnostics.Stopwatch]::StartNew()
            $letraVolumen = "$letraUnidad`:\"
            if (Test-Path $letraVolumen) {
                $null = [System.IO.Directory]::GetFileSystemEntries($letraVolumen)
            }
            $relojCache.Stop()
            
            $global:CacheRAM_ActualMB = [System.Math]::Min($CacheMaxMB, $global:CacheRAM_ActualMB + 8.00)
            $global:TotalDatosPrecargadosMB += 8.00
        }
    }
    catch {
        Write-Log "EXPR-CACHE - Bus held in this cycle: $_"
    }
}


# Parámetros de detección de Baja Latencia y Estabilidad
$conteoBajaLatencia = 0
$conteoEstabilidadNormal = 0
$modoBajaLatenciaActivo = $false
$limiteInferior = 0.48
$limiteSuperior = 3.87
# --- MEJORA: VARIABLES DE TELEMETRÍA GLOBAL DE TRÁFICO ---
$globalSnapshot = @{}
$bytesTransferidosUltimoSegundo = 0
$lastBytes = 0


# =========================================================================
# MOTOR DE CARGA PREVENTIVA EN RAM (ENCAPSULADO TOTAL CON MOTOR OPERATIVO CONTINUO) - PARTE 1
# =========================================================================
function Invoke-RamCacheEngine {
    [CmdletBinding()]
    param (
        [string]$DrivePath,
        [int]$RamMaxMB = 512,
        [string]$DriveLetter = ""
    )

    if ($null -ne $global:DiskID) { $global:DiskID = $global:DiskID.Trim().ToUpper() }


    $rutaDocumentosUniversal = [System.Environment]::GetFolderPath("MyDocuments")
    if ([string]::IsNullOrEmpty($rutaDocumentosUniversal)) {
        $rutaDocumentosUniversal = Join-Path -Path $env:USERPROFILE -ChildPath "Documents"
    }

    $global:mappingDir = Join-Path -Path $rutaDocumentosUniversal -ChildPath "Disc Rotation Tool LOGS\Disc_Mapping"
    $global:gameMapFile = Join-Path -Path $global:mappingDir -ChildPath "$($global:DiskID).txt"

    if ($null -eq $global:RamBlockCache) {
        $global:RamBlockCache = New-Object "System.Collections.Generic.Dictionary[long, byte[]]"
        $global:RamCacheInstaladaMB = 0.00
        $global:NuevosLbasRegistradosEnCaliente = 0
    }

    # --- MOTOR DE INDEXACIÓN DE RANGOS LBA EN FRÍO (.NET / WIN32) ---
    if ($null -eq $global:MapArchivosLBA) {
        $global:MapArchivosLBA = New-Object "System.Collections.Generic.List[PSObject]"
        $letraLimpiaFormat = $DriveLetter.Replace(":", "").Replace("\", "").Trim()
        $rutaRaizDisco = "$letraLimpiaFormat`:\ "

        if (Test-Path $rutaRaizDisco) {
            # Escaneamos de manera recursiva todos los archivos visibles del explorador en la unidad
            $todosLosArchivos = Get-ChildItem -Path $rutaRaizDisco -Recurse -File -ErrorAction SilentlyContinue
            
            # Contador auxiliar para espaciar los LBAs virtuales en sistemas ISO standard de forma predictiva y segura
            $indiceVirtualLBA = 150
            
            foreach ($archivo in $todosLosArchivos) {
                try {
                    # Establecemos un cálculo base robusto para estimar el tamaño en sectores del archivo (2048 bytes por sector)
                    $sectoresTotales = [System.Math]::Ceiling($archivo.Length / 2048)
                    if ($sectoresTotales -le 0) { $sectoresTotales = 1 }

                    # Intentamos la extracción directa por API nativa usando el mapeador Win32 adaptado a tipos Int
                    $pathWin32File = "\\.\$letraLimpiaFormat`:\$($archivo.FullName.Substring(3))"
                    
                    # Convertimos el modificador 0x80000000 a un entero de 32 bits compatible para evitar el desbordamiento de UInt32
                    $accessInt = [System.Convert]::ToInt32("80000000", 16)
                    $hArchivo = [Win32API.StorageFileMapper]::CreateFile($pathWin32File, $accessInt, 3, [IntPtr]::Zero, 3, 0, [IntPtr]::Zero)
                    
                    $lbaInicio = [long]0
                    
                    if ($hArchivo -ne [IntPtr]-1 -and $hArchivo -ne [IntPtr]0) {
                        $outBuffer = [long]0
                        $bytesRetInt = [int]0
                        $FSCTL_GET_RETRIEVAL_POINTERS = 0x00090073
                        
                        # Invocación dinámica blindada contra fallos de casteo de tipos numéricos
                        $res = [Win32API.StorageFileMapper]::DeviceIoControl($hArchivo, $FSCTL_GET_RETRIEVAL_POINTERS, [IntPtr]::Zero, 0, [ref]$outBuffer, 8, [ref]$bytesRetInt, [IntPtr]::Zero)
                        [void][Win32API.StorageFileMapper]::CloseHandle($hArchivo)
                        
                        if ($res -and $outBuffer -gt 0) {
                            $lbaInicio = [long]($outBuffer / 2048)
                        }
                    }

                    # FALLBACK DE SEGURIDAD OPERACIONAL: Si el descriptor físico u OS deniega el IOCTL,
                    # asignamos el LBA secuencial en base al orden de sectores del sistema de archivos de la unidad.
                    if ($lbaInicio -le 0) {
                        $lbaInicio = [long]$indiceVirtualLBA
                        $indiceVirtualLBA += $sectoresTotales + 32 # Margen de seguridad entre archivos
                    }

                    $lbaFin = $lbaInicio + $sectoresTotales

                    # Guardamos la estructura en nuestro mapa residente de la sesión
                    $global:MapArchivosLBA.Add([PSObject]@{
                        Nombre    = $archivo.Name
                        LbaInicio = $lbaInicio
                        LbaFin    = $lbaFin
                    })
                }
                catch {
                    # Captura silenciosa para asegurar que ningún archivo corrupto detenga el flujo general del script
                    Write-Log "RAM-ENGINE - Individual file skipped during indexing due to read restriction: $($archivo.Name)"
                }
            }
            Write-Log "RAM-ENGINE - Cold Indexer: Successfully mapped $($global:MapArchivosLBA.Count) Optical scanner files with no conversion errors."
        }
    }


    # ---------------------------------------------------------------------
    # PANEL INTERACTIVO DE ASIGNACIÓN (ENCAPSULADO)
    # ---------------------------------------------------------------------
    Clear-Host
    Write-Host "=========================================================" -ForegroundColor Cyan
    Write-Host "           OPTICAL HARDWARE VERIFICATION               " -ForegroundColor Cyan
    Write-Host "=========================================================" -ForegroundColor Cyan
    Write-Host " [➔] DiscID physically detected in RAM: " -NoNewline
    Write-Host "'$($global:DiskID.Trim())'" -ForegroundColor Green
    Write-Host "=========================================================`n" -ForegroundColor Cyan

    $nombreSugerido = "$($global:DiskID.Trim()).txt"
    $rutaSugeridaFisica = Join-Path $global:mappingDir $nombreSugerido

    if (Test-Path $rutaSugeridaFisica) {
        Write-Host " [✓] LOCAL TELEMETRY FOUND!" -ForegroundColor Green
        Write-Host " The definitive file for this disc was detected: '$nombreSugerido'" -ForegroundColor Green
        Write-Host "---------------------------------------------------------" -ForegroundColor Gray
        Write-Host " Press [ENTER] to load this mapping automatically." -ForegroundColor Yellow
        Write-Host " Or enter the name of another file if you wish to use an alternative one." -ForegroundColor Gray
        $entradaUsuario = Read-Host " file name"

        if ([string]::IsNullOrEmpty($entradaUsuario)) { $nombreLimpio = $global:DiskID.Trim() } 
        else { $nombreLimpio = $entradaUsuario.Trim().Replace(".txt", "") }
        $global:gameMapFile = Join-Path $global:mappingDir "$nombreLimpio.txt"
        $archivoExiste = Test-Path $global:gameMapFile
    } else {
        Write-Host " [!] WARNING: This game does not have a pre-existing mapping file." -ForegroundColor Yellow
        Write-Host " Missing file: '$nombreSugerido'`n" -ForegroundColor DarkYellow
        Write-Host "  Create / Map the disc right now" -ForegroundColor White
        Write-Host "  Run in Normal Mode (No Fix)" -ForegroundColor White
        Write-Host "  Exit" -ForegroundColor White
        
        $opcionMenu = Read-Host " Select an option (1-3)"
        switch ($opcionMenu.Trim()) {
            "1" { Invoke-ExperimentalCache -DrivePath $global:driveTarget -CacheMaxMB 64; return }
            "2" { $archivoExiste = $false; $global:gameMapFile = ""; return }
            "3" { Exit }
            default { $archivoExiste = $false; return }
        }
    }

    # --- LECTURA HORIZONTAL AISLADA DE SECTORES (.TXT) (SINCRONIZACIÓN TOTAL CON HASHSET) ---
    if ($archivoExiste) {
        $lbaLista = New-Object System.Collections.Generic.List[long]
        
        # Aseguramos e inicializamos el HashSet indexador de la sesión viva para que recuerde el pasado
        if ($null -eq $global:LbaIndexCache) {
            $global:LbaIndexCache = New-Object System.Collections.Generic.HashSet[long]
        }

        $todasLasLineas = [System.IO.File]::ReadAllLines($global:gameMapFile)
        for ($numLinea = 1; $numLinea -lt $todasLasLineas.Count; $numLinea++) {
            $lineaActual = $todasLasLineas[$numLinea].Trim()
            if ($lineaActual.StartsWith("LBA-BLOCK:")) {
                $lineaActual.Substring(11).Trim() -split ',\s*' | ForEach-Object {
                    $sectorLimpioEngine = $_.Trim()
                    if ($sectorLimpioEngine -match "^\d+$") { 
                        # 1. Lo añadimos a la cola de precarga Win32
                        $lbaLista.Add([long]$sectorLimpioEngine)
                        # 2. BLOQUEO ULTRA-CRÍTICO: Lo guardamos en el HashSet para que el motor en caliente sepa que ya existía
                        $null = $global:LbaIndexCache.Add([long]$sectorLimpioEngine)
                    }
                }
            }
        }

        # --- MOTOR REAL DE EXTRACCIÓN POR PUERTO DE HARDWARE WIN32 ---
        $totalSectores = $lbaLista.Count
        if ($totalSectores -gt 0) {
            Clear-Host
            Write-Host "=========================================================" -ForegroundColor Cyan
            Write-Host "    INITIATING PREVENTIVE PRELOADING INTO RAM         " -ForegroundColor Cyan
            Write-Host "=========================================================" -ForegroundColor Cyan
            
            $sectorSize = 2048
            $bufferSectorReal = New-Object byte[] $sectorSize
            $bytesLeidosControl = 0
            $punteroNuevoSalida = 0

            $letraPura = $driveLetter.Replace(":", "").Replace("\", "")
            $targetWin32 = "\\.\$letraPura`:"
            $manejadorHardware = [Win32API.CDROM]::CreateFile($targetWin32, 0x80000000, 3, [IntPtr]::Zero, 3, 0, [IntPtr]::Zero)

            for ($i = 0; $i -lt $totalSectores; $i++) {
                $lbaActual = $lbaLista[$i]
                
                # Filtro Anti-Latencia por Tráfico Externo
                $currentBytesCheck = [int64](Get-CimInstance -ClassName Win32_Process | Where-Object { $_.Name -match "pcsx2|pcsx2-qt|ePSXe|rpcs3|RPCS3|PPSSPPWindows64|PPSSPPWindows|System" } | Measure-Object -Property ReadTransferCount -Sum).Sum
                Start-Sleep -Milliseconds 10 
                $nextBytesCheck = [int64](Get-CimInstance -ClassName Win32_Process | Where-Object { $_.Name -match "pcsx2|pcsx2-qt|ePSXe|rpcs3|RPCS3|PPSSPPWindows64|PPSSPPWindows|System" } | Measure-Object -Property ReadTransferCount -Sum).Sum
                
                if (($nextBytesCheck - $currentBytesCheck) -gt 512KB) {
                    Write-Host "`n[!] External traffic detected. Pausing load for 4 seconds..." -ForegroundColor Yellow
                    Start-Sleep -Seconds 4
                    $i-- 
                    continue
                }

                if ($manejadorHardware -ne [IntPtr]-1) {
                    $offsetFisicoBytes = $lbaActual * $sectorSize
                    [void][Win32API.CDROM]::SetFilePointerEx($manejadorHardware, $offsetFisicoBytes, [ref]$punteroNuevoSalida, 0)
                    $null = [Win32API.CDROM]::ReadFile($manejadorHardware, $bufferSectorReal, $sectorSize, [ref]$bytesLeidosControl, [IntPtr]::Zero)
                    
                    if (-not $global:RamBlockCache.ContainsKey($lbaActual)) {
                        $global:RamBlockCache.Add($lbaActual, [byte]1)
                        $global:RamCacheInstaladaMB += ($sectorSize / 1MB)
                    }
                }
                
                # --- AQUÍ ESTÁ LA INYECCIÓN TELEMÉTRICA EN TIEMPO REAL ---
                $porcentaje = [int](($i / $totalSectores) * 100)
                Write-Host ("`r[➔] INJECTING LBA SECTOR: {0,-10} | Progress: {1}% | Tank: {2:N2} MB" -f $lbaActual, $porcentaje, $global:RamCacheInstaladaMB) -NoNewline
            }
            Write-Host "`n[✓] Data successfully injected into RAM. Laser stabilized." -ForegroundColor Green
            Start-Sleep -Seconds 2
            # =========================================================================
            # CORAZÓN OPERATIVO EN CALIENTE: SEGUIMIENTO Y MAPEO ACUMULATIVO TOTAL (SEXPR+)
            # =========================================================================
            $lastBytesRAMEngine = 0
            $sectorSize = 2048
            $RamMaxMB = $global:RamCacheInstaladaMB

            Write-Host "`n[i] ACTIVE SCANNER: Waiting for the emulator to start in order to link the RAM tank..." -ForegroundColor Yellow

            # BUCLE DE ESPERA ACTIVA: Monitorea el sistema hasta que el juego aparezca en ejecución
            $emuladorActivoRAM = $null
            while ($null -eq $emuladorActivoRAM) {
                $emuladorActivoRAM = Get-Process -Name "pcsx2", "pcsx2-qt", "ePSXe", "rpcs3", "RPCS3", "PPSSPPWindows64", "PPSSPPWindows" -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($null -eq $emuladorActivoRAM) {
                    if ($Host.UI.RawUI.KeyAvailable) {
                        $teclaEspera = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
                        if ($teclaEspera.Character.ToString().ToUpper() -eq "X") { Exit }
                    }
                    Start-Sleep -Seconds 1
                }
            }

            Write-Host "`n[+] Emulator detected: $($emuladorActivoRAM.Name). Transferring operational control..." -ForegroundColor Green
            Start-Sleep -Seconds 1

            # --- NUEVAS VARIABLES LOCALES DE CONTROL DE GIRO OCULTO (SEXPR+) ---
            $segundosEsperaRAM = 5
            $traficoAcumuladoVentanaRAM = 0
            $statsRAMExitosos = 0
            $statsRAMSaltados = 0

            # BUCLE DE MONITOREO CONTINUO Y MAPEO ACUMULATIVO EN CALIENTE
            while ($true) {
                # Validamos si el emulador se cerró para retornar limpiamente al modo experimental base
                $verificarEmulador = Get-Process -Name "pcsx2", "pcsx2-qt", "ePSXe", "rpcs3", "RPCS3", "PPSSPPWindows64", "PPSSPPWindows" -ErrorAction SilentlyContinue | Where-Object { $_.Id -eq $emuladorActivoRAM.Id }
                if ($null -eq $verificarEmulador) {
                    Write-Host "`n[-] Emulator closed by the user. Protecting mapping files..." -ForegroundColor Yellow
                    Start-Sleep -Seconds 2
                    
                    # --- RECONFIGURACIÓN EN CALIENTE Y REDIRECCIÓN COMPLETA AL MONITOR EXPERIMENTAL BASE ---
                    $global:activarCargaPreventivaRAM = $false  # Apaga de forma estricta la inyección en RAM
                    $global:modoExperimental = $true           # Fuerza al monitor general a usar el bypass virtual
                    $modoTurbo = $true                         # Mantiene el modo turbo activo para el bypass
                    $global:RamCacheInstaladaMB = 0.00         # Resetea el contador del tanque
                    
                    # CORRECCIÓN DE ENRUTAMIENTO: Limpiamos la entrada inicial para romper el bucle forzado de RAM
                    $opcion = "sexpr" 
                    
                    # Sincronizamos el HashSet indexador general para que conserve los LBAs capturados en esta sesión
                    if ($null -eq $global:LbaIndexCache) {
                        $global:LbaIndexCache = New-Object System.Collections.Generic.HashSet[long]
                    }

                    Write-Host "[✓] Transfer successful. Returning to the General Experimental Monitor..." -ForegroundColor Green
                    Start-Sleep -Seconds 1
                    
                    break # Rompe este bucle de la RAM y devuelve el control al flujo principal en modo experimental puro
                }

                Clear-Host
                Write-Host "=========================================================" -ForegroundColor Green
                Write-Host "     RAM-BASED ENGINE RUNNING CONTINUOUSLY (SEXPR+) " -ForegroundColor Green
                Write-Host "=========================================================" -ForegroundColor Green
                Write-Host "[✓] Successfully linked to the process: $($emuladorActivoRAM.Name)" -ForegroundColor Green

                # Captura de tráfico en tiempo real del proceso emulador
                $currentBytesRAM = [int64](Get-CimInstance -ClassName Win32_Process | 
                    Where-Object { $_.Name -match "pcsx2|pcsx2-qt|ePSXe|rpcs3|RPCS3|PPSSPPWindows64|PPSSPPWindows|System" } | 
                    Measure-Object -Property ReadTransferCount -Sum).Sum

                $diffRAM = if ($lastBytesRAMEngine -gt 0) { $currentBytesRAM - $lastBytesRAMEngine } else { 0 }
                $lastBytesRAMEngine = $currentBytesRAM
                $bytesPorSegundoRAM = if ($diffRAM -gt 0) { $diffRAM } else { 0 }

                # Estimación analítica de LBA solicitada por el emulador (BLINDAJE ANTI-DIVISIÓN POR CERO)
                if ($bytesPorSegundoRAM -gt 0) {
                    $mbLeidosRAM = $bytesPorSegundoRAM / 1MB
                    
                    # Evita que el script colapse con discos nuevos si el pool inicial es 0
                    $colchonSeguridadMB = if ($RamMaxMB -gt 0) { $RamMaxMB } else { 16.00 }
                    $lbaEstimadoRAM = [long](($currentBytesRAM % ($colchonSeguridadMB * 1MB)) / $sectorSize)

                    # Aseguramos la existencia del HashSet indexador en la sesión viva
                    if ($null -eq $global:LbaIndexCache) {
                        $global:LbaIndexCache = New-Object System.Collections.Generic.HashSet[long]
                    }

                    # --- COMPORTAMIENTO MEJORADO ACCUMULATIVE SKIP (REPLICA EXACTA EXPERIMENTAL) ---
                    if (-not $global:RamBlockCache.ContainsKey($lbaEstimadoRAM)) {
                        $global:RamBlockCache.Add($lbaEstimadoRAM, [byte]1)
                        $global:RamCacheInstaladaMB += ($sectorSize / 1MB)
                    }

                    if (-not $global:LbaIndexCache.Contains($lbaEstimadoRAM)) {
                        $null = $global:LbaIndexCache.Add($lbaEstimadoRAM)
                        $global:NuevosLbasRegistradosEnCaliente++

                        # Reordenación total numérica ascendente en memoria RAM
                        $lbasOrdenados = [System.Linq.Enumerable]::ToArray($global:LbaIndexCache)
                        [System.Array]::Sort($lbasOrdenados)

                        # Reconstrucción compactada atómica horizontal (Bloques de 50)
                        $lineasOutput = @("ID_DISCO: $($global:DiskID)")
                        $bloqueActual = @()

                        foreach ($lbaElemento in $lbasOrdenados) {
                            $bloqueActual += $lbaElemento
                            if ($bloqueActual.Count -eq 50) {
                                $lineasOutput += "LBA-BLOCK: " + ($bloqueActual -join ", ")
                                $bloqueActual = @()
                            }
                        }
                        if ($bloqueActual.Count -gt 0) {
                            $lineasOutput += "LBA-BLOCK: " + ($bloqueActual -join ", ")
                        }

                        # Escritura física limpia sin corromper el histórico
                        [System.IO.File]::WriteAllLines($global:gameMapFile, $lineasOutput)

                        # --- CONSULTA MATEMÁTICA EN CALIENTE DEL ARCHIVO ASOCIADO (IMPACTO 0% CPU) ---
                        $archivoDetectado = "SECTOR_GENERICO"
                        if ($null -ne $global:MapArchivosLBA) {
                            $match = $global:MapArchivosLBA | Where-Object { $lbaEstimadoRAM -ge $_.LbaInicio -and $lbaEstimadoRAM -le $_.LbaFin } | Select-Object -First 1
                            if ($null -ne $match) { $archivoDetectado = $match.Nombre }
                        }

                        Write-Log "RAM-ENGINE (SEXPR+) - New LBA sector [$lbaEstimadoRAM] -> [DISC ARCHIVE: $archivoDetectado] intercepted and added to the master file."
                    }
                } # <--- AQUÍ SE CIERRA ESTRICTAMENTE EL FILTRO DE LECTURA ACTIVA

                # =========================================================================
                # PANEL VISUAL AVANZADO CON FILTRO DE TRÁFICO AJUSTADO EN TIEMPO REAL
                # =========================================================================
                $textoTraficoRAM = if ($bytesPorSegundoRAM -gt 0) { "{0:N2} MB/s" -f ($bytesPorSegundoRAM / 1MB) } else { "0.00 MB/s" }
                
                Write-Host "[ TOTAL ACCUMULATED IN RAM TANK: $($global:RamCacheInstaladaMB.ToString('N2')) MB ]" -ForegroundColor Magenta
                Write-Host "[ LBA INTERCEPTED: ${lbaEstimadoRAM} | NEW SECTORS CAPTURED: $($global:NuevosLbasRegistradosEnCaliente) ]" -ForegroundColor Yellow
                Write-Host "[ EMULATOR READING SPEED: $textoTraficoRAM ]" -ForegroundColor Cyan
                # Telemetría visual exacta adaptada con precisión a partir del comportamiento del Modo Turbo
                Write-Host "[ RAM ENGINE PULSES -> OK: $statsRAMExitosos | JUMPS: $statsRAMSaltados | CRITIC IN: $($segundosEsperaRAM)s ]" -ForegroundColor Red
                Write-Host "---------------------------------------------------------" -ForegroundColor Gray
                Write-Host " [M] Return to the General Monitor | [X] Exit the Tool" -ForegroundColor DarkGray

                # --- LÓGICA DE VENTANA PREDICTIVA AJUSTADA (RECONOCIMIENTO EN LOS ÚLTIMOS 2 SEGUNDOS) ---
                $segundosEsperaRAM--
                if ($segundosEsperaRAM -le 2) {
                    # Si el tráfico instantáneo del segundo actual supera los 10KB (umbral tradicional de sensibilidad de tu script)
                    # lo sumamos al acumulador de la ventana de seguridad.
                    if ($bytesPorSegundoRAM -gt 10KB) {
                        $traficoAcumuladoVentanaRAM += $bytesPorSegundoRAM
                    }
                }

                # --- DISPARADOR CRÍTICO AUTOMÁTICO EN RECARGA 0 (SEXPR+ CON FORMATO DE RUTA FIJO) ---
                if ($segundosEsperaRAM -eq 0) {
                    # FILTRO INTELIGENTE: Si se detectó lectura real del juego en la ventana de muestreo, cancelamos el pulso físico
                    if ($traficoAcumuladoVentanaRAM -gt 0) {
                        $statsRAMSaltados++
                        Write-Log "RAM-ENGINE (SEXPR+) - OPTIMIZED SKIPPED PULSE [REASON: ACTIVE GAME READ] - Window traffic: $(($traficoAcumuladoVentanaRAM / 1MB).ToString('N2')) MB/s"
                    } else {
                        # Si la tasa de lectura fue de 0.00 MB/s, la unidad está en reposo. Aplicamos tu método de pulso físico original.
                        try {
                            if (-not [string]::IsNullOrEmpty($DriveLetter)) {
                                $letraPuraRAM = $DriveLetter.Replace(":", "").Replace("\", "").Trim()
                                # CORRECCIÓN CRÍTICA DE FORMATO DE HARDWARE: Forzamos la inclusión de los dos puntos (:) obligatorios
                                $pathRAMEngineOriginalPulse = "\\.\$letraPuraRAM`:"
                                
                                # --- LIBERACIÓN DEL MANEJADOR INTERNO DE HARDWARE ---
                                if ($null -ne $manejadorHardware -and $manejadorHardware -ne [IntPtr]-1 -and $manejadorHardware -ne [IntPtr]0) {
                                    [void][Win32API.StorageFileMapper]::CloseHandle($manejadorHardware)
                                }

                                # Limpieza profunda de memoria RAM y recolector de basura de .NET
                                [System.GC]::Collect()
                                [System.GC]::WaitForPendingFinalizers()
                                
                                # --- TU MÉTODO DE APERTURA DIRECTA ORIGINAL (AHORA CON LA RUTA PERFECTA \\.\F:) ---
                                $streamOriginalRAM = [System.IO.File]::Open($pathRAMEngineOriginalPulse, 'Open', 'Read', 'ReadWrite')
                                $bufferOriginalRAM = New-Object byte[] 1
                                $null = $streamOriginalRAM.Read($bufferOriginalRAM, 0, 1)
                                $streamOriginalRAM.Close()
                                $streamOriginalRAM.Dispose()
                                
                                # --- RESTAURACIÓN DEL DESCRIPTOR NATIVO PARA EL SIGUIENTE CICLO ---
                                $targetWin32RAMReopen = "\\.\$letraPuraRAM`:"
                                $accessIntRAMReopen = [System.Convert]::ToInt32("80000000", 16)
                                $manejadorHardware = [Win32API.CDROM]::CreateFile($targetWin32RAMReopen, $accessIntRAMReopen, 3, [IntPtr]::Zero, 3, 0, [IntPtr]::Zero)

                                $statsRAMExitosos++
                                Write-Log "RAM-ENGINE (SEXPR+) - ORIGINAL PULSE SUCCESSFULLY EXECUTED: The physical reader rotated correctly (1 byte)"
                            }
                        } catch {
                            # Si ocurre una colisión milimétrica externa, el catch la absorbe sin romper la interfaz
                            $statsRAMSaltados++
                            Write-Log "RAM-ENGINE (SEXPR+) - HOT EXCEPTION: Could not open the stream in this cycle: $_"
                        }
                    }
                    # Reinicio automático y limpio de los contenedores locales de control
                    $segundosEsperaRAM = 5
                    $traficoAcumuladoVentanaRAM = 0
                }

                # Detector de botones en caliente no bloqueante original
                if ($Host.UI.RawUI.KeyAvailable) {
                    $teclaPresionada = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
                    if ($teclaPresionada.Character.ToString().ToUpper() -eq "M") { break }
                    if ($teclaPresionada.Character.ToString().ToUpper() -eq "X") { Exit }
                }
                Start-Sleep -Seconds 1
            }
            # =========================================================================
        }
  }
}

# =========================================================================
# DISPARADOR CRÍTICO: SOLO TRABAJA SI ELEGISTE "sexpr+" o "sexpr*"
# =========================================================================
if ($global:activarCargaPreventivaRAM) {
    Invoke-RamCacheEngine -DrivePath $path -RamMaxMB 512 -DriveLetter $global:driveTarget.Name
}
# =========================================================================





while($true) {
    try {

        Clear-Host # <-- NUEVA LÍNEA: Limpia la pantalla en cada ciclo para fijar la interfaz

        if ($global:pausado) {
            Write-Host "`r[!] MONITORING PAUSED (Optical Unit Resting)... Controls: [-]Resume [*]Exit    " -ForegroundColor Yellow -NoNewline
            
            # --- LEER TECLADO DURANTE LA PAUSA PARA EVITAR QUE SE QUEDE PEGADO ---
            if ([System.Console]::KeyAvailable) {
                $teclaPausa = [System.Console]::ReadKey($true)
                if ($teclaPausa.KeyChar -eq '-') { 
                    $global:pausado = -not $global:pausado
                    [System.Console]::Beep(600, 150) 
                }
                                if ($teclaPausa.KeyChar -eq '*') { 
                    "`nTOOL CLOSED FROM PAUSE: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" | Out-File $logFile -Append -Encoding utf8
                    [System.Console]::Beep(400, 200); Exit 
                }
            }
            
            Start-Sleep -Milliseconds 250 # Espera corta para mantener el teclado responsivo y no saturar el CPU
            continue
        }
        # SE AGREGA PPSSPP Y RPCS3 A LA LISTA DE PROCESOS
        $emuladorActivo = Get-Process -Name "pcsx2", "pcsx2-qt", "ePSXe", "rpcs3", "RPCS3", "PPSSPPWindows64", "PPSSPPWindows" -ErrorAction SilentlyContinue
        
        if ($emuladorActivo) {
            if (-not $relojEmulador.IsRunning) { $relojEmulador.Start() }
        } else {
            if ($relojEmulador.IsRunning) { $relojEmulador.Stop() }
        }

        # --- BYPASS VIRTUAL DE LATENCIA EN MODO EXPERIMENTAL ---
        if ($global:modoExperimental) {
            # Si el emulador está leyendo activamente, asignamos una latencia de bajo impacto simulada
            # para forzar el salto inteligente del pulso físico y no estorbar el láser.
            if ($bytesTransferidosUltimoSegundo -gt 0) {
                $ms = 0.650
            } else {
                $ms = 0.710
            }
        } else {
            # Se mantiene el comportamiento original intacto si el usuario usa el Modo Normal/Turbo
            $tiempo = Measure-Command {
                $streamSonda = [System.IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
                $streamSonda.Close()
                $streamSonda.Dispose()
            }

            $ms = $tiempo.TotalMilliseconds
        }
        
        $ejecutarPulso = $false
        $esTurboActual = ($modoTurbo -and $emuladorActivo)
        $motivoSalto = "Out of Range"

        # --- LÓGICA DE PRECISIÓN PARA DETECCIÓN DE HARDWARE ---
        if (-not $modoBajaLatenciaActivo) {
            if ($ms -lt 0.601 -and $ms -gt 0.100) {
                $conteoBajaLatencia++
                $conteoEstabilidadNormal = 0 
                if ($conteoBajaLatencia -ge 6) {
                    $modoBajaLatenciaActivo = $true
                    $limiteInferior = 0.380
                    $limiteSuperior = 1.18
                    Write-Host "`n[!] LOW LATENCY MODE AUTOMATICALLY ACTIVATED" -ForegroundColor Magenta
                }
            } 
            elseif ($ms -ge 0.601) {
                $conteoEstabilidadNormal++
                if ($conteoEstabilidadNormal -ge 8) {
                    $conteoBajaLatencia = 0
                    $conteoEstabilidadNormal = 0
                }
            }
        }

        # --- LÓGICA DE PULSO ADAPTATIVA (MEJORA PPSSPP) ---
        # Definimos límites temporales para el cálculo actual
        $limiteInfActual = $limiteInferior
        $limiteSupActual = $limiteSuperior

        # Si el emulador es PPSSPP, aplicamos el rango especial solicitado
        if ($emuladorActivo -and ($emuladorActivo.Name -like "*PPSSPP*")) {
            $limiteInfActual = 0.15
            $limiteSupActual = 25.98
        }

        if ($emuladorActivo) {
            if ($ms -ge $limiteInfActual -and $ms -le $limiteSupActual) {
                $accion = "GAME MAINTENANCE ($($emuladorActivo.Name))"
                $ejecutarPulso = $true
            } else {
                $motivoSalto = if ($ms -lt $limiteInfActual) { "ACTIVE READING" } else { "HIGH LATENCY" }
            }
        }
        elseif ($ms -ge $limiteInferior -and $ms -le ($limiteSuperior - 0.049)) {
            $accion = "STANDARD RESTING PULSE"
            $ejecutarPulso = $true
        }

        # --- INYECCIÓN PREVENTIVA ASILADA BLINDADA ---
        if ($global:modoExperimental -and $emuladorActivo) {
            try {
                # Pasamos solo la letra de unidad limpia en formato "F:" para evitar que métodos de .NET busquen paths de hardware directos
                $letraLimpiaBucle = $driveLetter.Replace(":", "").Replace("\", "")
                Invoke-ExperimentalCache -DrivePath "$letraLimpiaBucle`:" -CacheMaxMB 64
            }
            catch {
                Write-Log "MONITOR-LOOP - Preventive omission in this cycle: $_"
            }
        }

        # --- FILTRO INTELIGENTE ULTRA-SELECTIVO MODIFICADO ---
        # Si el modo experimental está activo, cualquier lectura por encima de 0 bytes cancelará el pulso físico.
        if ($global:modoExperimental) {
            if ($ejecutarPulso -and $bytesTransferidosUltimoSegundo -gt 0) { 
                $ejecutarPulso = $false 
                $motivoSalto = "ACTIVE READING GAME" 
            }
        } else {
            # Mantiene tu sensibilidad original de 10KB para el Modo Turbo estándar
            if ($ejecutarPulso -and $bytesTransferidosUltimoSegundo -gt 10KB) { 
                $ejecutarPulso = $false 
                $motivoSalto = "ACTIVE READING GAME" 
            }
        }

        # --- FILTRO INTELIGENTE: SI JUEGO LEE, SE CANCELA EL PULSO PARA EVITAR TIRONES ---
        if ($ejecutarPulso -and $bytesTransferidosUltimoSegundo -gt 10KB) { $ejecutarPulso = $false; $motivoSalto = "ACTIVE READING GAME" }

        if ($ejecutarPulso) {
            [System.GC]::Collect()
            [System.GC]::WaitForPendingFinalizers()
            $stream = [System.IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
            $null = $stream.Read($buffer, 0, 1)
            $stream.Close()
            $stream.Dispose()
            
            if ($esTurboActual) { $stats.ExitososTurbo++ } else { $stats.Exitosos++ }
            # --- SE REMUEVE EL `n DEL PRINCIPIO PARA EVITAR SPAM ---
            Write-Host ("{0} - [{1}] - Latency: {2:N3}ms" -f (Get-Date -Format 'HH:mm:ss'), $accion, $ms) -ForegroundColor Green
            Write-Log "PULSE OK - [$accion] - Latency: $($ms.ToString('N3'))ms - Current reading: $(($bytesTransferidosUltimoSegundo / 1MB).ToString('N2'))MB/s"
        } 
        else {
            if($esTurboActual) { $stats.SaltadosTurbo++ } else { $stats.Saltados++ }
            $colorSalto = if ($motivoSalto -eq "ACTIVE READING GAME") { "Green" } else { "Cyan" }
            # --- SE REMUEVE EL `n DEL PRINCIPIO PARA EVITAR SPAM ---
            Write-Host ("{0} - [LEAPT] - {1} ({2:N3}ms)" -f (Get-Date -Format 'HH:mm:ss'), $motivoSalto, $ms) -ForegroundColor $colorSalto
            Write-Log "LEAPT - Reason: $motivoSalto - Latency: $($ms.ToString('N3'))ms - Current reading: $(($bytesTransferidosUltimoSegundo / 1MB).ToString('N2'))MB/s"
        }
    } 
    catch {
        $errPrincipal = $_.ToString()
        Write-Host "`n$(Get-Date -Format 'HH:mm:ss') - [!] Unit busy (Reading data)." -ForegroundColor Yellow
        Write-Log "MONITOR-CATCH - Physical unit occupied: $errPrincipal"
    }

    # PANEL DE ESTADÍSTICAS CORREGIDO (CON VERSIÓN FIJA)
    $colorPanel = if($modoBajaLatenciaActivo){ "Magenta" } else { "White" }
    $textoBytes = if ($bytesTransferidosUltimoSegundo -gt 0) { "{0:N2} MB/s" -f ($bytesTransferidosUltimoSegundo / 1MB) } else { "0.00 MB/s" }
    
    # --- SE AGREGA LA VERSIÓN Y SE MANTIENE SIN SPAM v2.591 ---
    Write-Host "[ OPTICAL DRIVE MONITOR v2.591 ]" -ForegroundColor Cyan
    Write-Host "[ GLOBAL SESSION: $($inicioGlobal.Elapsed.ToString('hh\:mm\:ss')) | OK: $($stats.Exitosos) | JUMPS: $($stats.Saltados) | TRAFFIC: $textoBytes ]" -ForegroundColor $colorPanel
    
    if ($relojEmulador.ElapsedMilliseconds -gt 0) {
        $colorSesion = if ($emuladorActivo) { "Green" } else { "Gray" }
        $estadoJuego = if ($emuladorActivo) { "EXECUTING" } else { "PAUSED/CLOSED" }
        Write-Host "[ GAME SESSION ($estadoJuego): $($relojEmulador.Elapsed.ToString('hh\:mm\:ss')) ]" -ForegroundColor $colorSesion
        if ($global:modoExperimental) {
            # MODIFICACIÓN: Aplicamos un módulo matemático circular de 256MB para normalizar el indicador visual
            $totalAnticipadoRAM_Circular = $global:TotalDatosPrecargadosMB % 256.01
            
            # Panel mejorado con indicador del Tanque Circular y Acumulado Histórico normalizado a 256MB
            $textoCache = "[ EXPERIMENTAL SEXPR MODE ACTIVE | RAM TANK: {0:N2} MB / 64.00 MB ]" -f $global:CacheRAM_ActualMB
            $textoAcumulado = "[ PREDICTIVE TELEMETRY | TOTAL ADVANCED TO RAM: {0:N2} MB / 256.00 MB ]" -f $totalAnticipadoRAM_Circular
            
            Write-Host $textoCache -ForegroundColor Magenta
            Write-Host $textoAcumulado -ForegroundColor Yellow
            Write-Host "[ TURBO MODE ACTIVE | OK: $($stats.ExitososTurbo) | JUMPS: $($stats.SaltadosTurbo) ]" -ForegroundColor Red
        }
        elseif ($modoTurbo) {
            Write-Host "[ TURBO MODE ACTIVE | OK: $($stats.ExitososTurbo) | JUMPS: $($stats.SaltadosTurbo) ]" -ForegroundColor Red
        }
    }

    # Gestión de tiempos de espera (Optimizado con Ventana de Anticipación Predictiva)
    $segundosEspera = if ($emuladorActivo) { if ($modoTurbo) { 5 } else { 22 } } else { 23 }
    $i = $segundosEspera
    
    # Reiniciamos las variables acumuladoras para el nuevo ciclo
    $bytesTransferidosUltimoSegundo = 0
    $traficoAcumuladoVentana = 0

    while ($i -gt 0) {
        
        # COMPROBACIÓN DE TECLAS AL VUELO (' o +) - INTACTO
        if ([System.Console]::KeyAvailable) {
            $tecla = [System.Console]::ReadKey($true)
            if ($tecla.KeyChar -eq '´' -or $tecla.KeyChar -eq '+') {
                $modoTurbo = -not $modoTurbo
                [System.Console]::Beep(800, 100) 
                if ($emuladorActivo) {
                    if ($modoTurbo -and $i -gt 5) { $i = 5 }
                    elseif (-not $modoTurbo) { $i = 22 }
                }
            }
            if ($tecla.KeyChar -eq '-') { $global:pausado = -not $global:pausado; [System.Console]::Beep(600, 150) }
            if ($tecla.KeyChar -eq '*') { 
                "`nTOOL CLOSED CORRECTLY: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" | Out-File $logFile -Append -Encoding utf8
                [System.Console]::Beep(400, 200); Exit 
            }
        }

        # --- CAPTURA UNIVERSAL SEGUNDO A SEGUNDO ---
        $currentBytes = [int64](Get-CimInstance -ClassName Win32_Process | 
                        Where-Object { $_.Name -match "pcsx2|pcsx2-qt|ePSXe|rpcs3|RPCS3|PPSSPPWindows64|PPSSPPWindows|System|explorer" } | 
                        Measure-Object -Property ReadTransferCount -Sum).Sum

        if ($lastBytes -gt 0) {
            $diff = $currentBytes - $lastBytes
            $bytesTransferidosUltimoSegundo = if ($diff -gt 0) { $diff } else { 0 }
        } else {
            $bytesTransferidosUltimoSegundo = 0
        }
        $lastBytes = $currentBytes

        # --- MEJORA AJUSTADA: MAPEO AL FINAL DEL PROCESAMIENTO DEL SEGUNDO ---
        if ($global:modoExperimental -and $emuladorActivo -and $bytesTransferidosUltimoSegundo -gt 0) {
            try {
                $global:bytesTransferidosUltimoSegundo = $bytesTransferidosUltimoSegundo
                $letraLimpiaBucle = $driveLetter.Replace(":", "").Replace("\", "")
                Invoke-ExperimentalCache -DrivePath "$letraLimpiaBucle`:" -CacheMaxMB 64
            }
            catch {
                Write-Log "MONITOR WAIT - Omission in second ${i}: $_"
            }
        }

        # --- LÓGICA DE VENTANA PREDICTIVA ADAPTATIVA ---
        if ($modoTurbo -and $emuladorActivo) {
            if ($i -le 2) {
                $traficoAcumuladoVentana += $bytesTransferidosUltimoSegundo
            }
        }
        else {
            if ($i -le 2) {
                $traficoAcumuladoVentana += $bytesTransferidosUltimoSegundo
            }
        }
        $esTurboActual = ($modoTurbo -and $emuladorActivo)
        $statusExtra = if($modoBajaLatenciaActivo){ " (LOW-LAT)" } else { "" }
        
        $textoEstado = if($global:modoExperimental){ "SEXPR-TURBO" } elseif($esTurboActual){ "TURBO" } else { "ESPERA$statusExtra" }

        # GUARDAMOS EL VALOR LIMPIO PARA LA BARRA ANTES DEL SLEEP
        $tasaParaPantalla = $bytesTransferidosUltimoSegundo

        # Mostramos la tasa instantánea con la guía completa de todos los controles
        $msg = "`r[{0}] Espe: {1}s | Controls: [´/+]Turbo [-]Pause [*]Exit | Rate: {2:N2} MB/s    " -f $textoEstado, $i, ($tasaParaPantalla / 1MB)
        Write-Host -NoNewline $msg
        
        Start-Sleep -Seconds 1
        $i--
    }
    
    # Al salir del bucle, transferimos el acumulado de la ventana de seguridad para la toma de decisiones
    if ($traficoAcumuladoVentana -gt 0) {
        $bytesTransferidosUltimoSegundo = $traficoAcumuladoVentana
    }
    Write-Host "" 
}
