# =====================================================================
#  Pruebas de regresion HTTP de LogiTrans Express (Dia 16)
#
#  Verifica salud, autenticacion, validaciones y el flujo completo de los
#  cinco microservicios. Crea datos temporales con un sufijo unico y los
#  elimina al final (salvo que se use -KeepData).
#
#  Requisitos:
#    - MySQL iniciado y base logitrans importada (scripts\import-db.ps1).
#    - Los 5 microservicios levantados (scripts\start-all.ps1).
#
#  Uso:
#    powershell -ExecutionPolicy Bypass -File scripts\regression.ps1
#    powershell -ExecutionPolicy Bypass -File scripts\regression.ps1 -KeepData
# =====================================================================

param(
    [switch]$KeepData
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'lib.ps1')

$Base = @{
    auth        = 'http://127.0.0.1:8001'
    conductores = 'http://127.0.0.1:8002'
    vehiculos   = 'http://127.0.0.1:8003'
    rutas       = 'http://127.0.0.1:8004'
    viajes      = 'http://127.0.0.1:8005'
}

$Mysql = ''
try { $Mysql = Resolve-MySqlBin } catch { $Mysql = '' }

$script:Pass = 0
$script:Fail = 0
$script:Token = $null
$script:Suffix = (Get-Date -Format 'yyyyMMddHHmmssfff')
$script:Ids = @{
    conductor      = $null
    vehiculo       = $null
    ruta           = $null
    programaciones = New-Object System.Collections.Generic.List[int]
}
$script:Values = @{
    documento     = "REG$script:Suffix"
    licencia      = "LIC-REG$script:Suffix"
    correo        = "reg$script:Suffix@logitrans.test"
    placa         = "R" + $script:Suffix.Substring($script:Suffix.Length - 8)
    ciudad_origen = "Origen$script:Suffix"
    ciudad_destino = "Destino$script:Suffix"
    observaciones = "Prueba de regresion $script:Suffix"
}

function ConvertFrom-JsonSafe {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    try { return ($Text | ConvertFrom-Json) } catch { return $null }
}

function Invoke-Api {
    param(
        [string]$Method,
        [string]$Url,
        [object]$Body = $null,
        [string]$RawBody = $null,
        [string]$Token = $null,
        [switch]$NoAuth
    )

    $headers = @{ Accept = 'application/json' }
    $effectiveToken = if ($NoAuth) { $null } elseif ($Token) { $Token } else { $script:Token }
    if ($effectiveToken) { $headers['Authorization'] = "Bearer $effectiveToken" }

    $params = @{
        Uri             = $Url
        Method          = $Method
        Headers         = $headers
        UseBasicParsing = $true
        TimeoutSec      = 15
    }

    if ($null -ne $Body) {
        $json = $Body | ConvertTo-Json -Depth 8 -Compress
        $params['ContentType'] = 'application/json; charset=utf-8'
        $params['Body'] = [System.Text.Encoding]::UTF8.GetBytes($json)
    } elseif (-not [string]::IsNullOrEmpty($RawBody)) {
        $params['ContentType'] = 'application/json; charset=utf-8'
        $params['Body'] = [System.Text.Encoding]::UTF8.GetBytes($RawBody)
    }

    try {
        $response = Invoke-WebRequest @params

        if ($response.RawContentStream) {
            $text = [System.Text.Encoding]::UTF8.GetString($response.RawContentStream.ToArray())
        } else {
            $text = [string] $response.Content
        }

        return [pscustomobject]@{
            Status = [int] $response.StatusCode
            Text   = $text
            Data   = (ConvertFrom-JsonSafe $text)
        }
    }
    catch {
        $webResponse = $_.Exception.Response
        if ($null -eq $webResponse) { throw }

        $status = [int] $webResponse.StatusCode
        $text = ''

        if ($webResponse -is [System.Net.HttpWebResponse]) {
            $reader = New-Object System.IO.StreamReader(
                $webResponse.GetResponseStream(),
                [System.Text.Encoding]::UTF8
            )
            $text = $reader.ReadToEnd()
            $reader.Close()
        } elseif ($webResponse.Content) {
            $text = $webResponse.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        }

        return [pscustomobject]@{
            Status = $status
            Text   = $text
            Data   = (ConvertFrom-JsonSafe $text)
        }
    }
}

function Write-Check {
    param(
        [string]$Name,
        [bool]$Ok,
        [string]$Detail = ''
    )

    if ($Ok) {
        $script:Pass++
        Write-Host ("  [OK]    {0}" -f $Name) -ForegroundColor Green
    } else {
        $script:Fail++
        Write-Host ("  [FALLO] {0}" -f $Name) -ForegroundColor Red
        if ($Detail) {
            Write-Host ("          {0}" -f $Detail) -ForegroundColor DarkYellow
        }
    }
}

function Test-Status {
    param(
        [string]$Name,
        [object]$Response,
        [int]$Expected
    )

    $ok = ($null -ne $Response) -and ($Response.Status -eq $Expected)
    $detail = if ($ok) {
        ''
    } else {
        "esperado $Expected, recibido $($Response.Status). Cuerpo: $($Response.Text)"
    }

    Write-Check -Name $Name -Ok $ok -Detail $detail
}

function Test-Contains {
    param(
        [string]$Name,
        [object]$Response,
        [string]$Field,
        [object]$Value
    )

    $items = @($Response.Data)
    $found = $false

    foreach ($item in $items) {
        if ($null -ne $item -and [string] $item.$Field -eq [string] $Value) {
            $found = $true
            break
        }
    }

    Write-Check -Name $Name -Ok $found -Detail "no se encontro $Field = $Value en la respuesta"
}

function Invoke-MySql {
    param([string]$Sql)

    if (-not $Mysql -or -not (Test-Path $Mysql)) {
        Write-Warning "No se encontro el cliente MySQL; los datos de prueba no se limpiaron."
        return
    }

    & $Mysql -u root -D logitrans -e $Sql 2>&1 | Out-Null

    if ($LASTEXITCODE -ne 0) {
        Write-Warning "La limpieza de datos devolvio el codigo $LASTEXITCODE."
    }
}

function Invoke-Cleanup {
    if ($KeepData) {
        Write-Host ''
        Write-Host 'Datos de prueba conservados en la base (-KeepData).' -ForegroundColor Yellow
        return
    }

    $obs      = $script:Values.observaciones
    $doc      = $script:Values.documento
    $placa    = $script:Values.placa
    $origen   = $script:Values.ciudad_origen
    $destino  = $script:Values.ciudad_destino

    $sql = @"
DELETE FROM seguimientos_viajes
 WHERE programacion_viaje_id IN (SELECT id FROM programaciones_viajes WHERE observaciones = '$obs');
DELETE FROM programaciones_viajes WHERE observaciones = '$obs';
DELETE FROM conductores WHERE documento = '$doc';
DELETE FROM vehiculos WHERE placa = '$placa';
DELETE FROM rutas WHERE ciudad_origen = '$origen' AND ciudad_destino = '$destino';
"@

    Invoke-MySql $sql
    Write-Host ''
    Write-Host 'Datos temporales de la prueba eliminados.' -ForegroundColor DarkGray
}

Write-Host ''
Write-Host '=========================================================' -ForegroundColor Cyan
Write-Host ' Regresion HTTP - LogiTrans Express' -ForegroundColor Cyan
Write-Host '=========================================================' -ForegroundColor Cyan

try {
    # -----------------------------------------------------------------
    # 1. Salud de los cinco servicios
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '1. Salud de los microservicios' -ForegroundColor Cyan

    foreach ($name in @('auth', 'conductores', 'vehiculos', 'rutas', 'viajes')) {
        try {
            $health = Invoke-Api -Method GET -Url "$($Base[$name])/health" -NoAuth
            $ok = $health.Status -eq 200 -and $null -ne $health.Data -and $health.Data.status -eq 'ok'
            Write-Check -Name "GET /health ($name)" -Ok $ok -Detail $health.Text
        }
        catch {
            Write-Check -Name "GET /health ($name)" -Ok $false -Detail $_.Exception.Message
        }
    }

    if ($script:Fail -gt 0) {
        throw 'Hay servicios sin respuesta. Ejecute scripts\start-all.ps1 y scripts\health-check.ps1.'
    }

    # -----------------------------------------------------------------
    # 2. Autenticacion y proteccion de endpoints
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '2. Autenticacion' -ForegroundColor Cyan

    $badLogin = Invoke-Api -Method POST -Url "$($Base.auth)/login" -NoAuth `
        -Body @{ usuario = 'admin'; password = 'clave-incorrecta' }
    Test-Status -Name 'POST /login con clave incorrecta -> 401' -Response $badLogin -Expected 401

    $login = Invoke-Api -Method POST -Url "$($Base.auth)/login" -NoAuth `
        -Body @{ usuario = 'admin'; password = 'admin123' }
    Test-Status -Name 'POST /login con admin -> 200' -Response $login -Expected 200
    $script:Token = $login.Data.token
    Write-Check -Name 'El login devuelve token de 64 caracteres' `
        -Ok ($null -ne $script:Token -and $script:Token.Length -eq 64) `
        -Detail "token recibido: $script:Token"

    $loginCorreo = Invoke-Api -Method POST -Url "$($Base.auth)/login" -NoAuth `
        -Body @{ correo = 'admin@logitrans.com'; password = 'admin123' }
    Test-Status -Name 'POST /login con correo -> 200' -Response $loginCorreo -Expected 200
    if ($loginCorreo.Data.token) { $script:Token = $loginCorreo.Data.token }

    $validate = Invoke-Api -Method GET -Url "$($Base.auth)/validate"
    Test-Status -Name 'GET /validate con token valido -> 200' -Response $validate -Expected 200

    $protected = @(
        @{ Nombre = 'conductores'; Url = "$($Base.conductores)/conductores" },
        @{ Nombre = 'vehiculos';   Url = "$($Base.vehiculos)/vehiculos" },
        @{ Nombre = 'rutas';       Url = "$($Base.rutas)/rutas" },
        @{ Nombre = 'programaciones'; Url = "$($Base.rutas)/programaciones" },
        @{ Nombre = 'viajes';      Url = "$($Base.viajes)/viajes" },
        @{ Nombre = 'seguimientos'; Url = "$($Base.viajes)/seguimientos" }
    )

    foreach ($case in $protected) {
        $response = Invoke-Api -Method GET -Url $case.Url -NoAuth
        Test-Status -Name "GET $($case.Nombre) sin token -> 401" -Response $response -Expected 401
    }

    $badToken = Invoke-Api -Method GET -Url "$($Base.conductores)/conductores" -Token 'token-invalido'
    Test-Status -Name 'Token invalido -> 401' -Response $badToken -Expected 401

    # -----------------------------------------------------------------
    # 3. Conductores: CRUD, busquedas, estado y validaciones
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '3. ms-conductores' -ForegroundColor Cyan

    $listaConductores = Invoke-Api -Method GET -Url "$($Base.conductores)/conductores"
    Test-Status -Name 'GET /conductores -> 200' -Response $listaConductores -Expected 200

    $estadoInvalido = Invoke-Api -Method GET -Url "$($Base.conductores)/conductores?estado=volando"
    Test-Status -Name 'Filtro de estado invalido -> 422' -Response $estadoInvalido -Expected 422

    $sinCampos = Invoke-Api -Method POST -Url "$($Base.conductores)/conductores" -Body @{}
    Test-Status -Name 'Crear conductor sin campos -> 422' -Response $sinCampos -Expected 422

    $conductorBase = @{
        nombres                    = 'Regression'
        apellidos                  = 'Tester'
        documento                  = $script:Values.documento
        telefono                   = '3001234567'
        correo                     = $script:Values.correo
        numero_licencia            = $script:Values.licencia
        categoria_licencia         = 'C2'
        fecha_vencimiento_licencia = '2030-12-31'
        estado                     = 'disponible'
    }

    $licenciaVencida = $conductorBase.Clone()
    $licenciaVencida['fecha_vencimiento_licencia'] = '2000-01-01'
    $response = Invoke-Api -Method POST -Url "$($Base.conductores)/conductores" -Body $licenciaVencida
    Test-Status -Name 'Crear conductor con licencia vencida -> 422' -Response $response -Expected 422

    $correoInvalido = $conductorBase.Clone()
    $correoInvalido['correo'] = 'correo-invalido'
    $response = Invoke-Api -Method POST -Url "$($Base.conductores)/conductores" -Body $correoInvalido
    Test-Status -Name 'Crear conductor con correo invalido -> 422' -Response $response -Expected 422

    $crearConductor = Invoke-Api -Method POST -Url "$($Base.conductores)/conductores" -Body $conductorBase
    Test-Status -Name 'Crear conductor valido -> 201' -Response $crearConductor -Expected 201
    $script:Ids.conductor = $crearConductor.Data.id

    $duplicado = Invoke-Api -Method POST -Url "$($Base.conductores)/conductores" -Body $conductorBase
    Test-Status -Name 'Documento duplicado -> 409' -Response $duplicado -Expected 409

    $buscar = Invoke-Api -Method GET -Url "$($Base.conductores)/conductores?documento=$($script:Values.documento)"
    Test-Status -Name 'Buscar conductor por documento -> 200' -Response $buscar -Expected 200
    Test-Contains -Name 'La busqueda devuelve el conductor creado' -Response $buscar `
        -Field 'documento' -Value $script:Values.documento

    $detalle = Invoke-Api -Method GET -Url "$($Base.conductores)/conductores/$($script:Ids.conductor)"
    Test-Status -Name 'GET /conductores/{id} -> 200' -Response $detalle -Expected 200

    $estadoMalo = Invoke-Api -Method PATCH -Url "$($Base.conductores)/conductores/$($script:Ids.conductor)/estado" `
        -Body @{ estado = 'volando' }
    Test-Status -Name 'Cambiar conductor a estado invalido -> 422' -Response $estadoMalo -Expected 422

    $inactivo = Invoke-Api -Method PATCH -Url "$($Base.conductores)/conductores/$($script:Ids.conductor)/estado" `
        -Body @{ estado = 'inactivo' }
    Test-Status -Name 'Cambiar conductor a inactivo -> 200' -Response $inactivo -Expected 200
    Write-Check -Name 'El conductor queda inactivo' `
        -Ok ($null -ne $inactivo.Data -and $inactivo.Data.estado -eq 'inactivo') `
        -Detail $inactivo.Text

    $disponible = Invoke-Api -Method PATCH -Url "$($Base.conductores)/conductores/$($script:Ids.conductor)/estado" `
        -Body @{ estado = 'disponible' }
    Test-Status -Name 'Cambiar conductor a disponible -> 200' -Response $disponible -Expected 200

    $conductorEditado = $conductorBase.Clone()
    $conductorEditado['telefono'] = '3109998877'
    $editarConductor = Invoke-Api -Method PUT -Url "$($Base.conductores)/conductores/$($script:Ids.conductor)" `
        -Body $conductorEditado
    Test-Status -Name 'Editar conductor -> 200' -Response $editarConductor -Expected 200

    $noExisteConductor = Invoke-Api -Method GET -Url "$($Base.conductores)/conductores/999999"
    Test-Status -Name 'GET conductor inexistente -> 404' -Response $noExisteConductor -Expected 404

    # -----------------------------------------------------------------
    # 4. Vehiculos: CRUD, busquedas, estado y validaciones
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '4. ms-vehiculos' -ForegroundColor Cyan

    $listaVehiculos = Invoke-Api -Method GET -Url "$($Base.vehiculos)/vehiculos"
    Test-Status -Name 'GET /vehiculos -> 200' -Response $listaVehiculos -Expected 200

    $capacidadCero = Invoke-Api -Method POST -Url "$($Base.vehiculos)/vehiculos" -Body @{
        placa = 'ZZZ999'; tipo_vehiculo = 'Camion'; capacidad_carga = 0; modelo = '2020'; marca = 'Prueba'
    }
    Test-Status -Name 'Crear vehiculo con capacidad 0 -> 422' -Response $capacidadCero -Expected 422

    $placaDuplicada = Invoke-Api -Method POST -Url "$($Base.vehiculos)/vehiculos" -Body @{
        placa = 'ABC123'; tipo_vehiculo = 'Camion'; capacidad_carga = 10; modelo = '2020'; marca = 'Prueba'
    }
    Test-Status -Name 'Placa duplicada -> 409' -Response $placaDuplicada -Expected 409

    $vehiculoBase = @{
        placa = $script:Values.placa
        tipo_vehiculo = 'Camion'
        capacidad_carga = 10.5
        modelo = '2024'
        marca = 'Prueba'
        estado = 'disponible'
    }

    $crearVehiculo = Invoke-Api -Method POST -Url "$($Base.vehiculos)/vehiculos" -Body $vehiculoBase
    Test-Status -Name 'Crear vehiculo valido -> 201' -Response $crearVehiculo -Expected 201
    $script:Ids.vehiculo = $crearVehiculo.Data.id

    $buscarPlaca = Invoke-Api -Method GET -Url "$($Base.vehiculos)/vehiculos?placa=$($script:Values.placa)"
    Test-Status -Name 'Buscar vehiculo por placa -> 200' -Response $buscarPlaca -Expected 200
    Test-Contains -Name 'La busqueda devuelve el vehiculo creado' -Response $buscarPlaca `
        -Field 'placa' -Value $script:Values.placa

    $porTipo = Invoke-Api -Method GET -Url "$($Base.vehiculos)/vehiculos/tipo/Camion"
    Test-Status -Name 'Buscar vehiculos por tipo -> 200' -Response $porTipo -Expected 200

    $mantenimiento = Invoke-Api -Method PATCH -Url "$($Base.vehiculos)/vehiculos/$($script:Ids.vehiculo)/estado" `
        -Body @{ estado = 'mantenimiento' }
    Test-Status -Name 'Cambiar vehiculo a mantenimiento -> 200' -Response $mantenimiento -Expected 200

    $disponibleVehiculo = Invoke-Api -Method PATCH -Url "$($Base.vehiculos)/vehiculos/$($script:Ids.vehiculo)/estado" `
        -Body @{ estado = 'disponible' }
    Test-Status -Name 'Volver vehiculo a disponible -> 200' -Response $disponibleVehiculo -Expected 200

    $vehiculoEditado = $vehiculoBase.Clone()
    $vehiculoEditado['capacidad_carga'] = 15.75
    $editarVehiculo = Invoke-Api -Method PUT -Url "$($Base.vehiculos)/vehiculos/$($script:Ids.vehiculo)" `
        -Body $vehiculoEditado
    Test-Status -Name 'Editar capacidad del vehiculo -> 200' -Response $editarVehiculo -Expected 200

    $noExisteVehiculo = Invoke-Api -Method GET -Url "$($Base.vehiculos)/vehiculos/999999"
    Test-Status -Name 'GET vehiculo inexistente -> 404' -Response $noExisteVehiculo -Expected 404

    # -----------------------------------------------------------------
    # 5. Rutas: CRUD, duplicados, distancia y busquedas
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '5. ms-rutas' -ForegroundColor Cyan

    $listaRutas = Invoke-Api -Method GET -Url "$($Base.rutas)/rutas"
    Test-Status -Name 'GET /rutas -> 200' -Response $listaRutas -Expected 200

    $rutaDuplicada = Invoke-Api -Method POST -Url "$($Base.rutas)/rutas" -Body @{
        ciudad_origen = 'Bogota'; ciudad_destino = 'Medellin'; distancia = 415; tiempo_estimado = '8 horas'
    }
    Test-Status -Name 'Ruta duplicada (sin distinguir mayusculas) -> 409' -Response $rutaDuplicada -Expected 409

    $distanciaCero = Invoke-Api -Method POST -Url "$($Base.rutas)/rutas" -Body @{
        ciudad_origen = 'CiudadA'; ciudad_destino = 'CiudadB'; distancia = 0; tiempo_estimado = '1 hora'
    }
    Test-Status -Name 'Crear ruta con distancia 0 -> 422' -Response $distanciaCero -Expected 422

    $rutaBase = @{
        ciudad_origen = $script:Values.ciudad_origen
        ciudad_destino = $script:Values.ciudad_destino
        distancia = 100.50
        tiempo_estimado = '2 horas'
        observaciones = $script:Values.observaciones
    }

    $crearRuta = Invoke-Api -Method POST -Url "$($Base.rutas)/rutas" -Body $rutaBase
    Test-Status -Name 'Crear ruta valida -> 201' -Response $crearRuta -Expected 201
    $script:Ids.ruta = $crearRuta.Data.id

    $buscarCiudad = Invoke-Api -Method GET -Url "$($Base.rutas)/rutas?ciudad=$($script:Values.ciudad_origen)"
    Test-Status -Name 'Buscar rutas por ciudad -> 200' -Response $buscarCiudad -Expected 200
    Test-Contains -Name 'La busqueda devuelve la ruta creada' -Response $buscarCiudad `
        -Field 'id' -Value $script:Ids.ruta

    $porCiudad = Invoke-Api -Method GET -Url "$($Base.rutas)/rutas/ciudad/$($script:Values.ciudad_destino)"
    Test-Status -Name 'GET /rutas/ciudad/{ciudad} -> 200' -Response $porCiudad -Expected 200

    $tiempos = Invoke-Api -Method GET -Url "$($Base.rutas)/rutas/tiempos"
    Test-Status -Name 'GET /rutas/tiempos -> 200' -Response $tiempos -Expected 200
    Test-Contains -Name 'Los tiempos incluyen la ruta creada' -Response $tiempos `
        -Field 'id' -Value $script:Ids.ruta

    $rutaEditada = $rutaBase.Clone()
    $rutaEditada['distancia'] = 123.45
    $editarRuta = Invoke-Api -Method PUT -Url "$($Base.rutas)/rutas/$($script:Ids.ruta)" `
        -Body $rutaEditada
    Test-Status -Name 'Editar distancia de la ruta -> 200' -Response $editarRuta -Expected 200

    $noExisteRuta = Invoke-Api -Method GET -Url "$($Base.rutas)/rutas/999999"
    Test-Status -Name 'GET ruta inexistente -> 404' -Response $noExisteRuta -Expected 404

    # -----------------------------------------------------------------
    # 6. Programacion: referencias, fechas, disponibilidad y estados
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '6. ms-rutas - programaciones' -ForegroundColor Cyan

    $hoy = Get-Date
    $fecha10 = $hoy.AddDays(10).ToString('yyyy-MM-dd')
    $fecha11 = $hoy.AddDays(11).ToString('yyyy-MM-dd')
    $fecha12 = $hoy.AddDays(12).ToString('yyyy-MM-dd')
    $fecha13 = $hoy.AddDays(13).ToString('yyyy-MM-dd')
    $fecha14 = $hoy.AddDays(14).ToString('yyyy-MM-dd')
    $fecha15 = $hoy.AddDays(15).ToString('yyyy-MM-dd')
    $fechaAyer = $hoy.AddDays(-1).ToString('yyyy-MM-dd')

    $listaProgramaciones = Invoke-Api -Method GET -Url "$($Base.rutas)/programaciones"
    Test-Status -Name 'GET /programaciones -> 200' -Response $listaProgramaciones -Expected 200

    $conductorInexistente = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = 999999; vehiculo_id = $script:Ids.vehiculo; ruta_id = $script:Ids.ruta
        fecha_salida = $fecha10; hora_salida = '06:00'; fecha_estimada_llegada = $fecha10
    }
    Test-Status -Name 'Programar con conductor inexistente -> 422' -Response $conductorInexistente -Expected 422

    $conductorInactivo = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = 3; vehiculo_id = $script:Ids.vehiculo; ruta_id = $script:Ids.ruta
        fecha_salida = $fecha10; hora_salida = '06:00'; fecha_estimada_llegada = $fecha10
    }
    Test-Status -Name 'Programar con conductor inactivo -> 409' -Response $conductorInactivo -Expected 409

    $vehiculoMantenimiento = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = $script:Ids.conductor; vehiculo_id = 3; ruta_id = $script:Ids.ruta
        fecha_salida = $fecha10; hora_salida = '06:00'; fecha_estimada_llegada = $fecha10
    }
    Test-Status -Name 'Programar con vehiculo en mantenimiento -> 409' -Response $vehiculoMantenimiento -Expected 409

    $fechaPasada = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = $script:Ids.conductor; vehiculo_id = $script:Ids.vehiculo; ruta_id = $script:Ids.ruta
        fecha_salida = $fechaAyer; hora_salida = '06:00'; fecha_estimada_llegada = $fechaAyer
    }
    Test-Status -Name 'Programar con fecha pasada -> 422' -Response $fechaPasada -Expected 422

    $llegadaAnterior = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = $script:Ids.conductor; vehiculo_id = $script:Ids.vehiculo; ruta_id = $script:Ids.ruta
        fecha_salida = $fecha10; hora_salida = '06:00'; fecha_estimada_llegada = $fechaAyer
    }
    Test-Status -Name 'Llegada anterior a la salida -> 422' -Response $llegadaAnterior -Expected 422

    $prog1 = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = $script:Ids.conductor; vehiculo_id = $script:Ids.vehiculo; ruta_id = $script:Ids.ruta
        fecha_salida = $fecha10; hora_salida = '06:00'; fecha_estimada_llegada = $fecha10
        observaciones = $script:Values.observaciones
    }
    Test-Status -Name 'Programar viaje valido -> 201' -Response $prog1 -Expected 201
    $script:Ids.programaciones.Add([int] $prog1.Data.id)
    Write-Check -Name 'El viaje nace en estado programado' `
        -Ok ($null -ne $prog1.Data -and $prog1.Data.estado -eq 'programado') `
        -Detail $prog1.Text

    $solapada = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = $script:Ids.conductor; vehiculo_id = $script:Ids.vehiculo; ruta_id = 1
        fecha_salida = $fecha10; hora_salida = '18:00'; fecha_estimada_llegada = $fecha10
        observaciones = $script:Values.observaciones
    }
    Test-Status -Name 'Programacion solapada en la misma fecha -> 409' -Response $solapada -Expected 409

    $filtrarConductor = Invoke-Api -Method GET -Url "$($Base.rutas)/programaciones?conductor_id=$($script:Ids.conductor)"
    Test-Status -Name 'Filtrar programaciones por conductor -> 200' -Response $filtrarConductor -Expected 200
    Test-Contains -Name 'El filtro devuelve la programacion creada' -Response $filtrarConductor `
        -Field 'id' -Value $prog1.Data.id

    $reprogramar = Invoke-Api -Method PUT -Url "$($Base.rutas)/programaciones/$($prog1.Data.id)" -Body @{
        fecha_salida = $fecha11; hora_salida = '07:30'; fecha_estimada_llegada = $fecha11
        observaciones = $script:Values.observaciones
    }
    Test-Status -Name 'Reprogramar viaje -> 200' -Response $reprogramar -Expected 200

    $estadoMsViajes = Invoke-Api -Method PATCH -Url "$($Base.rutas)/programaciones/$($prog1.Data.id)" `
        -Body @{ estado = 'en_transito' }
    Test-Status -Name 'ms-rutas rechaza estados gestionados por ms-viajes -> 409' `
        -Response $estadoMsViajes -Expected 409

    $cancelar = Invoke-Api -Method PATCH -Url "$($Base.rutas)/programaciones/$($prog1.Data.id)" `
        -Body @{ estado = 'cancelado' }
    Test-Status -Name 'Cancelar programacion -> 200' -Response $cancelar -Expected 200

    $reprogramarCancelada = Invoke-Api -Method PATCH -Url "$($Base.rutas)/programaciones/$($prog1.Data.id)" `
        -Body @{ observaciones = 'Intento sobre cancelada' }
    Test-Status -Name 'Reprogramar una programacion cancelada -> 409' `
        -Response $reprogramarCancelada -Expected 409

    $prog2 = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = $script:Ids.conductor; vehiculo_id = $script:Ids.vehiculo; ruta_id = $script:Ids.ruta
        fecha_salida = $fecha12; hora_salida = '06:00'; fecha_estimada_llegada = $fecha12
        observaciones = $script:Values.observaciones
    }
    Test-Status -Name 'Programar segundo viaje para el flujo -> 201' -Response $prog2 -Expected 201
    $script:Ids.programaciones.Add([int] $prog2.Data.id)

    $prog3 = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = $script:Ids.conductor; vehiculo_id = $script:Ids.vehiculo; ruta_id = $script:Ids.ruta
        fecha_salida = $fecha13; hora_salida = '08:00'; fecha_estimada_llegada = $fecha13
        observaciones = $script:Values.observaciones
        estado = 'finalizado'
    }
    Test-Status -Name 'Programar tercer viaje (estado enviado se ignora) -> 201' -Response $prog3 -Expected 201
    $script:Ids.programaciones.Add([int] $prog3.Data.id)
    Write-Check -Name 'POST /programaciones ignora el estado enviado' `
        -Ok ($null -ne $prog3.Data -and $prog3.Data.estado -eq 'programado') `
        -Detail $prog3.Text

    $prog4 = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = $script:Ids.conductor; vehiculo_id = $script:Ids.vehiculo; ruta_id = $script:Ids.ruta
        fecha_salida = $fecha14; hora_salida = '09:00'; fecha_estimada_llegada = $fecha14
        observaciones = $script:Values.observaciones
    }
    Test-Status -Name 'Programar cuarto viaje (inicio por cambio de estado) -> 201' -Response $prog4 -Expected 201
    $script:Ids.programaciones.Add([int] $prog4.Data.id)

    # -----------------------------------------------------------------
    # 7. Viajes: iniciar, novedades, transiciones, finalizar e historial
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '7. ms-viajes' -ForegroundColor Cyan

    $listaViajes = Invoke-Api -Method GET -Url "$($Base.viajes)/viajes"
    Test-Status -Name 'GET /viajes -> 200' -Response $listaViajes -Expected 200

    $finalizarSinIniciar = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/finalizar"
    Test-Status -Name 'Finalizar un viaje no iniciado -> 409' -Response $finalizarSinIniciar -Expected 409

    $iniciar = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/iniciar" `
        -Body @{ novedad = 'Inicio desde la prueba de regresion.' }
    Test-Status -Name 'Iniciar viaje -> 200' -Response $iniciar -Expected 200
    Write-Check -Name 'El viaje queda en transito' `
        -Ok ($null -ne $iniciar.Data -and $iniciar.Data.programacion.estado -eq 'en_transito') `
        -Detail $iniciar.Text

    $iniciarDosVeces = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/iniciar"
    Test-Status -Name 'Iniciar un viaje ya iniciado -> 409' -Response $iniciarDosVeces -Expected 409

    $novedadVacia = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/novedades" `
        -Body @{ novedad = '' }
    Test-Status -Name 'Novedad vacia -> 422' -Response $novedadVacia -Expected 422

    $novedadLarga = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/novedades" `
        -Body @{ novedad = ('x' * 1001) }
    Test-Status -Name 'Novedad de mas de 1000 caracteres -> 422' -Response $novedadLarga -Expected 422

    $novedad = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/novedades" `
        -Body @{ novedad = 'Retraso controlado en la prueba.'; estado = 'retrasado' }
    Test-Status -Name 'Registrar novedad y pasar a retrasado -> 201' -Response $novedad -Expected 201
    Write-Check -Name 'La novedad actualiza el estado del viaje' `
        -Ok ($null -ne $novedad.Data -and $novedad.Data.programacion.estado -eq 'retrasado') `
        -Detail $novedad.Text

    $estadoInvalidoViaje = Invoke-Api -Method PATCH -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/estado" `
        -Body @{ estado = 'volando' }
    Test-Status -Name 'Cambiar viaje a estado inexistente -> 422' -Response $estadoInvalidoViaje -Expected 422

    $sinEstado = Invoke-Api -Method PATCH -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/estado" -Body @{}
    Test-Status -Name 'Cambiar estado sin enviar estado -> 422' -Response $sinEstado -Expected 422

    $transicionInvalida = Invoke-Api -Method PATCH -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/estado" `
        -Body @{ estado = 'programado' }
    Test-Status -Name 'Transicion retrasado -> programado -> 409' `
        -Response $transicionInvalida -Expected 409

    $volverTransito = Invoke-Api -Method PATCH -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/estado" `
        -Body @{ estado = 'en_transito' }
    Test-Status -Name 'Transicion retrasado -> en_transito -> 200' -Response $volverTransito -Expected 200

    $finalizar = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/finalizar" `
        -Body @{ novedad = 'Cierre desde la prueba de regresion.' }
    Test-Status -Name 'Finalizar viaje iniciado -> 200' -Response $finalizar -Expected 200
    Write-Check -Name 'El viaje queda finalizado' `
        -Ok ($null -ne $finalizar.Data -and $finalizar.Data.programacion.estado -eq 'finalizado') `
        -Detail $finalizar.Text

    $iniciarFinalizado = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/iniciar"
    Test-Status -Name 'Iniciar un viaje finalizado -> 409' -Response $iniciarFinalizado -Expected 409

    $novedadFinalizado = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/novedades" `
        -Body @{ novedad = 'Novedad posterior al cierre.' }
    Test-Status -Name 'Registrar novedad en viaje finalizado -> 409' `
        -Response $novedadFinalizado -Expected 409

    $historial = Invoke-Api -Method GET -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/historial"
    Test-Status -Name 'GET historial del viaje -> 200' -Response $historial -Expected 200
    $totalSeguimientos = 0
    if ($null -ne $historial.Data -and $null -ne $historial.Data.seguimientos) {
        $totalSeguimientos = @($historial.Data.seguimientos).Count
    }
    Write-Check -Name 'El historial tiene iniciar, novedad y finalizacion' `
        -Ok ($totalSeguimientos -ge 3) -Detail "seguimientos recibidos: $totalSeguimientos"

    $seguimientosViaje = Invoke-Api -Method GET -Url "$($Base.viajes)/seguimientos?programacion_viaje_id=$($prog2.Data.id)"
    Test-Status -Name 'GET /seguimientos filtrado por viaje -> 200' -Response $seguimientosViaje -Expected 200

    $seguimientosFinal = Invoke-Api -Method GET -Url "$($Base.viajes)/seguimientos?programacion_viaje_id=$($prog2.Data.id)&estado=finalizado"
    Test-Status -Name 'GET /seguimientos filtrado por estado -> 200' -Response $seguimientosFinal -Expected 200

    $porFecha = Invoke-Api -Method GET -Url "$($Base.viajes)/viajes?fecha=$fecha12"
    Test-Status -Name 'Filtrar viajes por fecha -> 200' -Response $porFecha -Expected 200

    # Iniciar mediante PATCH /estado debe dejar el seguimiento y permitir
    # finalizar después (antes daba 409 porque no había evidencia de inicio).
    $iniciarPorEstado = Invoke-Api -Method PATCH -Url "$($Base.viajes)/viajes/$($prog4.Data.id)/estado" `
        -Body @{ estado = 'en_transito' }
    Test-Status -Name 'Iniciar por PATCH /estado -> 200' -Response $iniciarPorEstado -Expected 200

    $finalizarPorEstado = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog4.Data.id)/finalizar"
    Test-Status -Name 'Finalizar despues de iniciar por PATCH -> 200' -Response $finalizarPorEstado -Expected 200

    $historialProg4 = Invoke-Api -Method GET -Url "$($Base.viajes)/viajes/$($prog4.Data.id)/historial"
    $tieneInicio = $false
    if ($null -ne $historialProg4.Data -and $null -ne $historialProg4.Data.seguimientos) {
        $tieneInicio = @($historialProg4.Data.seguimientos | Where-Object { $_.estado -eq 'en_transito' }).Count -ge 1
    }
    Write-Check -Name 'El inicio por PATCH queda en el historial' -Ok $tieneInicio -Detail $historialProg4.Text

    $cancelarViaje = Invoke-Api -Method PATCH -Url "$($Base.viajes)/viajes/$($prog3.Data.id)/estado" `
        -Body @{ estado = 'cancelado' }
    Test-Status -Name 'Cancelar viaje desde ms-viajes -> 200' -Response $cancelarViaje -Expected 200

    $iniciarCancelado = Invoke-Api -Method POST -Url "$($Base.viajes)/viajes/$($prog3.Data.id)/iniciar"
    Test-Status -Name 'Iniciar un viaje cancelado -> 409' -Response $iniciarCancelado -Expected 409

    $viajeInexistente = Invoke-Api -Method GET -Url "$($Base.viajes)/viajes/999999"
    Test-Status -Name 'GET viaje inexistente -> 404' -Response $viajeInexistente -Expected 404

    # -----------------------------------------------------------------
    # 7b. Eliminacion de viajes cerrados (solo finalizado/cancelado)
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '7b. Eliminacion de viajes cerrados' -ForegroundColor Cyan

    $prog5 = Invoke-Api -Method POST -Url "$($Base.rutas)/programaciones" -Body @{
        conductor_id = $script:Ids.conductor; vehiculo_id = $script:Ids.vehiculo; ruta_id = $script:Ids.ruta
        fecha_salida = $fecha15; hora_salida = '10:00'; fecha_estimada_llegada = $fecha15
        observaciones = $script:Values.observaciones
    }
    Test-Status -Name 'Programar viaje para probar eliminacion -> 201' -Response $prog5 -Expected 201
    $script:Ids.programaciones.Add([int] $prog5.Data.id)

    $eliminarActivo = Invoke-Api -Method DELETE -Url "$($Base.rutas)/programaciones/$($prog5.Data.id)"
    Test-Status -Name 'Eliminar un viaje programado -> 409' -Response $eliminarActivo -Expected 409

    $cancelarProg5 = Invoke-Api -Method PATCH -Url "$($Base.viajes)/viajes/$($prog5.Data.id)/estado" `
        -Body @{ estado = 'cancelado' }
    Test-Status -Name 'Cancelar viaje antes de eliminar -> 200' -Response $cancelarProg5 -Expected 200

    $eliminarProg5 = Invoke-Api -Method DELETE -Url "$($Base.rutas)/programaciones/$($prog5.Data.id)"
    Test-Status -Name 'Eliminar un viaje cancelado -> 200' -Response $eliminarProg5 -Expected 200
    Write-Check -Name 'La respuesta confirma el id eliminado' `
        -Ok ($null -ne $eliminarProg5.Data -and [int] $eliminarProg5.Data.id -eq [int] $prog5.Data.id) `
        -Detail $eliminarProg5.Text

    $eliminarProg5OtraVez = Invoke-Api -Method DELETE -Url "$($Base.rutas)/programaciones/$($prog5.Data.id)"
    Test-Status -Name 'Eliminar dos veces el mismo viaje -> 404' -Response $eliminarProg5OtraVez -Expected 404

    $eliminarConHistorial = Invoke-Api -Method DELETE -Url "$($Base.rutas)/programaciones/$($prog2.Data.id)"
    Test-Status -Name 'Eliminar un viaje finalizado con historial -> 200' `
        -Response $eliminarConHistorial -Expected 200
    Write-Check -Name 'La eliminacion borra tambien los seguimientos' `
        -Ok ($null -ne $eliminarConHistorial.Data -and [int] $eliminarConHistorial.Data.seguimientos_eliminados -ge 3) `
        -Detail $eliminarConHistorial.Text

    $historialBorrado = Invoke-Api -Method GET -Url "$($Base.viajes)/viajes/$($prog2.Data.id)/historial"
    Test-Status -Name 'El historial del viaje eliminado -> 404' -Response $historialBorrado -Expected 404

    # -----------------------------------------------------------------
    # 8. Proteccion de referencias (no borrar recursos con viajes)
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '8. Proteccion de referencias' -ForegroundColor Cyan

    $borrarConductor = Invoke-Api -Method DELETE -Url "$($Base.conductores)/conductores/$($script:Ids.conductor)"
    Test-Status -Name 'Eliminar conductor con programaciones -> 409' -Response $borrarConductor -Expected 409

    $borrarVehiculo = Invoke-Api -Method DELETE -Url "$($Base.vehiculos)/vehiculos/$($script:Ids.vehiculo)"
    Test-Status -Name 'Eliminar vehiculo con programaciones -> 409' -Response $borrarVehiculo -Expected 409

    $borrarRuta = Invoke-Api -Method DELETE -Url "$($Base.rutas)/rutas/$($script:Ids.ruta)"
    Test-Status -Name 'Eliminar ruta con programaciones -> 409' -Response $borrarRuta -Expected 409

    # -----------------------------------------------------------------
    # 9. Errores globales en JSON
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '9. Contrato JSON de errores' -ForegroundColor Cyan

    $rutaInexistente = Invoke-Api -Method GET -Url "$($Base.auth)/ruta-inexistente"
    Test-Status -Name 'Ruta inexistente -> 404 JSON' -Response $rutaInexistente -Expected 404
    Write-Check -Name 'El 404 usa { message }' `
        -Ok ($null -ne $rutaInexistente.Data -and $rutaInexistente.Data.message -eq 'Ruta no encontrada.') `
        -Detail $rutaInexistente.Text

    $metodoInvalido = Invoke-Api -Method DELETE -Url "$($Base.auth)/login"
    Test-Status -Name 'Metodo no permitido -> 405 JSON' -Response $metodoInvalido -Expected 405

    $jsonMalo = Invoke-Api -Method POST -Url "$($Base.conductores)/conductores" -RawBody '{'
    Test-Status -Name 'JSON mal formado -> 400 JSON' -Response $jsonMalo -Expected 400
    Write-Check -Name 'El 400 usa { message }' `
        -Ok ($null -ne $jsonMalo.Data -and -not [string]::IsNullOrWhiteSpace($jsonMalo.Data.message)) `
        -Detail $jsonMalo.Text

    # -----------------------------------------------------------------
    # 10. Logout
    # -----------------------------------------------------------------
    Write-Host ''
    Write-Host '10. Cierre de sesion' -ForegroundColor Cyan

    $logout = Invoke-Api -Method POST -Url "$($Base.auth)/logout"
    Test-Status -Name 'POST /logout -> 200' -Response $logout -Expected 200

    $tokenInvalido = Invoke-Api -Method GET -Url "$($Base.auth)/validate"
    Test-Status -Name 'GET /validate despues del logout -> 401' -Response $tokenInvalido -Expected 401
}
catch {
    Write-Host ''
    Write-Host ("Error inesperado: {0}" -f $_.Exception.Message) -ForegroundColor Red
    $script:Fail++
}
finally {
    Invoke-Cleanup
}

Write-Host ''
Write-Host '=========================================================' -ForegroundColor Cyan
Write-Host (" Resultado: {0} correctas, {1} fallidas" -f $script:Pass, $script:Fail) -ForegroundColor Cyan
Write-Host '=========================================================' -ForegroundColor Cyan

if ($script:Fail -gt 0) {
    exit 1
}

Write-Host 'Regresion completada sin fallos.' -ForegroundColor Green
exit 0
