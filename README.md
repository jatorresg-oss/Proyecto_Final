# LogiTrans Express

Sistema Web de Control de Rutas y Transporte de Carga. Repositorio único del
proyecto: contiene el **frontend** y los **5 microservicios** del backend, todos
conectados a una sola base de datos (`logitrans`).

- **Frontend:** HTML5, CSS3 y JavaScript Vanilla (`fetch`).
- **Backend:** PHP 8 + Slim Framework 4 + Eloquent ORM + Composer.
- **Base de datos:** MySQL / MariaDB, base única `logitrans`.
- **Autenticación:** token simple validado contra la tabla `usuarios`.

## Estructura

```
frontend-logistica/
├─ instalar.bat                  Inicio rápido: instala dependencias (Windows)
├─ iniciar.bat                   Inicio rápido: levanta el sistema (Windows)
├─ frontend/                     Interfaz web (puerto 5501)
│  ├─ index.html                 Inicio de sesión
│  ├─ pages/
│  │  ├─ dashboard.html          Panel con contadores y salidas activas
│  │  ├─ conductores.html        ABM de conductores
│  │  ├─ vehiculos.html          ABM de vehículos
│  │  ├─ rutas.html              ABM de rutas y tiempos estimados
│  │  ├─ programacion.html       Programación de viajes
│  │  ├─ viajes.html             Listado de viajes
│  │  └─ viaje-detalle.html      Detalle, novedades e historial
│  ├─ css/styles.css
│  └─ js/                        api.js, auth.js, login.js, dashboard.js,
│                                ui.js, conductores.js, vehiculos.js,
│                                rutas.js, programacion.js, viajes.js,
│                                viaje-detalle.js
├─ backend/
│  ├─ ms-auth/                   Autenticación            (8001)
│  ├─ ms-conductores/            Conductores              (8002)
│  ├─ ms-vehiculos/              Vehículos                (8003)
│  ├─ ms-rutas/                  Rutas y programación     (8004)
│  └─ ms-viajes/                 Viajes y seguimiento     (8005)
├─ db/
│  ├─ logitrans.sql              Esquema único + datos de prueba
│  └─ README.md                  Instrucciones de importación
├─ docs/
│  ├─ endpoints.md               Catálogo centralizado de la API (Día 16)
│  ├─ contrato-programacion.md   Contrato de la programación (Día 10)
│  ├─ flujo-integracion.md       Flujo end-to-end y pruebas (Día 14)
│  └─ qa-validaciones.md         Matriz PDF → implementación → pruebas (Día 15)
├─ scripts/
│  ├─ lib.ps1                    Detección portable de PHP, Composer y MySQL
│  ├─ setup.ps1                  Crea .env e instala vendor/ (una sola vez)
│  ├─ start-all.ps1              Levanta frontend y servicios
│  ├─ health-check.ps1           Verifica /health y el frontend
│  ├─ import-db.ps1              Importa db/logitrans.sql
│  └─ regression.ps1             Regresión HTTP de los 5 servicios (Día 16)
└─ README.md
```

Cada microservicio es **independiente**: tiene su propio `composer.json`,
`vendor/`, `.env` y puerto, y mantiene el patrón del profesor
(`Controllers / Models / Presentation\Repositories / Presentation\Routers /
Middlewares / global`). Comparten únicamente la base de datos `logitrans`.

## Requisitos

- PHP **8.0 o superior** con las extensiones `pdo_mysql`, `mbstring`,
  `fileinfo` y `openssl` (XAMPP ya las incluye).
- Composer 2 (`C:\xampp\php\composer.phar` en XAMPP).
- MySQL / MariaDB iniciados.

Los `composer.json` de los 5 servicios declaran `"php": "^8.0"` y fijan
`"config": { "platform": { "php": "8.0.30" } }`, de modo que Composer resuelve
dependencias compatibles con PHP 8.0 aunque se instale en un equipo con otra
versión.

Los scripts detectan PHP, Composer y MySQL automáticamente (PATH, XAMPP en
`C:\`, `D:\`, `E:\` y rutas típicas de MariaDB/MySQL en `C:\Program Files`). Si
usas rutas distintas, define `LOGITRANS_PHP_BIN`, `LOGITRANS_COMPOSER`,
`LOGITRANS_MYSQL_BIN` y/o `LOGITRANS_MYSQLD_BIN`.

## Puesta en marcha

### Inicio rápido en Windows (doble clic)

En un equipo recién clonado, con XAMPP instalado:

1. **`instalar.bat`**: detecta PHP y Composer, crea el `.env` de cada
   microservicio e instala `vendor/` en los 5 servicios. Al final pregunta si
   deseas importar la base de datos `[S/N]`; si respondes `S`, intenta arrancar
   MySQL y ejecuta `scripts\import-db.ps1`.
2. **`iniciar.bat`**: comprueba MySQL (lo arranca si es necesario), avisa de
   puertos ocupados, levanta los 5 microservicios (`8001`–`8005`) y el frontend
   (`5501`), y abre el navegador en <http://127.0.0.1:5501>.

> La importación de `db/logitrans.sql` **recrea las tablas** (`DROP TABLE`), por
> eso `instalar.bat` solo pregunta al final y no se ejecuta en cada arranque. Si
> no quieres perder datos, responde `N` y haz copia de seguridad antes.

### 1. Base de datos

```powershell
powershell -ExecutionPolicy Bypass -File scripts\import-db.ps1
```

o desde phpMyAdmin importando `db/logitrans.sql`. Ver `db/README.md`. El script
acepta `-DbHost`, `-DbPort`, `-DbUser`, `-DbPassword` y `-SqlFile` si tu MySQL
usa credenciales distintas de `root` sin contraseña.

### 2. Dependencias (una sola vez)

La forma portable, sin rutas fijas:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\setup.ps1
# -Force recrea .env y reinstala vendor/
```

Equivale a ejecutar Composer en cada servicio:

```powershell
C:\xampp\php\php.exe C:\xampp\php\composer.phar install --working-dir=backend\ms-auth
C:\xampp\php\php.exe C:\xampp\php\composer.phar install --working-dir=backend\ms-conductores
C:\xampp\php\php.exe C:\xampp\php\composer.phar install --working-dir=backend\ms-vehiculos
C:\xampp\php\php.exe C:\xampp\php\composer.phar install --working-dir=backend\ms-rutas
C:\xampp\php\php.exe C:\xampp\php\composer.phar install --working-dir=backend\ms-viajes
```

### 3. Servicios y frontend

```powershell
powershell -ExecutionPolicy Bypass -File scripts\start-all.ps1
powershell -ExecutionPolicy Bypass -File scripts\health-check.ps1 -IncludeFrontend
```

`start-all.ps1` valida que PHP sea 8.0 o superior y admite `-BindHost 0.0.0.0`
(acceso desde la red local), `-NoFrontend` y `-NoServices`. `health-check.ps1`
reintenta cada comprobación y acepta `-ServerHost`, `-Retries` y
`-DelaySeconds`.

Abrir <http://127.0.0.1:5501>.

### Arranque manual (una terminal por servicio)

```powershell
cd backend\ms-auth;        C:\xampp\php\php.exe -S 127.0.0.1:8001 -t public
cd backend\ms-conductores; C:\xampp\php\php.exe -S 127.0.0.1:8002 -t public
cd backend\ms-vehiculos;   C:\xampp\php\php.exe -S 127.0.0.1:8003 -t public
cd backend\ms-rutas;       C:\xampp\php\php.exe -S 127.0.0.1:8004 -t public
cd backend\ms-viajes;      C:\xampp\php\php.exe -S 127.0.0.1:8005 -t public
cd frontend;               C:\xampp\php\php.exe -S 127.0.0.1:5501
```

> El puerto 5500 está ocupado por el listener de Oracle (`tnslsnr`); por eso el
> frontend usa el 5501.

## Endpoints

| Servicio | Puerto | Base | Endpoints implementados |
|---|---|---|---|
| ms-auth | 8001 | `logitrans` | `GET /health`, `POST /login`, `GET /validate`, `POST /logout`, `GET /usuarios` |
| ms-conductores | 8002 | `logitrans` | `GET /health`, CRUD de `/conductores`, búsquedas y cambio de estado |
| ms-vehiculos | 8003 | `logitrans` | `GET /health`, CRUD de `/vehiculos`, búsquedas y cambio de estado |
| ms-rutas | 8004 | `logitrans` | `GET /health`, CRUD de `/rutas`, búsquedas, tiempos y CRUD de programaciones (alta, filtros, reprogramación y cancelación) |
| ms-viajes | 8005 | `logitrans` | `GET /health`, `GET /viajes`, `GET /viajes/{id}`, `GET /viajes/{id}/historial`, iniciar, cambio de estado, novedades, finalizar y `GET /seguimientos` con filtros |

El catálogo completo, con cuerpos, respuestas y códigos de error, está en
[`docs/endpoints.md`](docs/endpoints.md). Cada servicio documenta además su
contrato en su propio `README.md` y en `endpoints.http`. El contrato de
programación de viajes (implementado en el Día 10 y conectado al frontend en el
Día 11) está en
[`docs/contrato-programacion.md`](docs/contrato-programacion.md).

## Autenticación

Todos los endpoints excepto `/health` y `POST /login` requieren la cabecera
`Authorization: Bearer <token>`. El token se obtiene con:

```http
POST http://127.0.0.1:8001/login
Content-Type: application/json

{ "usuario": "admin", "password": "admin123" }
```

Cada microservicio valida el token contra la tabla `usuarios` de `logitrans`
(consultando directamente la base compartida; no hay comunicación HTTP entre
servicios). El frontend guarda el token en `sessionStorage` y valida la sesión
al cargar el panel.

## Usuarios de prueba

| Usuario | Contraseña | Rol |
|---|---|---|
| `admin` | `admin123` | administrador |
| `logistica` | `logistica123` | logistica |

## Estado del proyecto

- **Día 1:** esqueleto de los 5 servicios, CORS, `/health`, login maquetado.
- **Día 2:** consolidación en un solo repositorio, base única `logitrans` con
  las 6 tablas, modelos ajustados y datos de prueba.
- **Día 3:** login, logout y `/validate` en ms-auth; middleware de token en los
  5 microservicios; guard de sesión en el frontend.
- **Día 4:** CRUD de conductores con búsquedas, cambio de estado y validaciones.
- **Día 5:** frontend de conductores: tabla con badges, filtros, formulario de
  alta/edición, cambio de estado y eliminación.
- **Día 6:** CRUD de vehículos con búsquedas por placa/estado/tipo, cambio de
  estado y validaciones.
- **Día 7:** frontend de vehículos y refactor de `api.js`/`ui.js` compartidos
  por los módulos de conductores y vehículos.
- **Día 8:** CRUD de rutas en ms-rutas con duplicados validados en PHP,
  distancia > 0, búsqueda por ciudad y consulta de tiempos estimados.
- **Día 9:** frontend de rutas (tabla, filtros, formulario y tiempos estimados)
  y diseño del contrato de programación para el Día 10.
- **Día 10:** programación de viajes en ms-rutas: alta, filtros, detalle,
  reprogramación y cancelación, con validación de disponibilidad en backend.
- **Día 11:** frontend de programación (catálogos dinámicos, filtros, alta,
  reprogramación y cancelación) y base de lectura de viajes en ms-viajes.
- **Día 12:** ms-viajes gestiona el viaje: iniciar, transiciones de estado,
  novedades y finalización, con registro en `seguimientos_viajes`.
- **Día 13:** historial por viaje y filtros en `/seguimientos` (ms-viajes) y
  frontend de viajes con detalle, novedades, estados e historial.
- **Día 14:** integración end-to-end del flujo (programar → iniciar → novedad →
  estado → finalizar), corrección de la carga de catálogos y panel operativo con
  contadores de los cinco servicios, salidas activas y accesos directos al
  detalle. Ver [`docs/flujo-integracion.md`](docs/flujo-integracion.md).
- **Día 15:** QA de las validaciones del PDF, contrato JSON de errores (404/405/
  400/500), corrección del inicio por `PATCH /estado`, eliminación de la fuga de
  SQL y actualización de `README.md` y `endpoints.http`. Ver
  [`docs/qa-validaciones.md`](docs/qa-validaciones.md).
- **Día 16:** catálogo centralizado [`docs/endpoints.md`](docs/endpoints.md),
  seeds de demostración con los cinco estados de viaje y regresión HTTP
  automatizada (`scripts/regression.ps1`, 121 comprobaciones, 0 fallos).
- **Día 17 (4 dic 2026):** verificación final del sistema levantado
  (`health-check` OK + `scripts/regression.ps1` con 121/121 correctas). Se
  añadieron `instalar.bat`, `iniciar.bat` y los scripts portables `lib.ps1` /
  `setup.ps1`, compatibles con PHP 8.0, para instalar y arrancar el sistema en
  otros equipos sin editar rutas. Proyecto listo para la prueba limpia de
  entrega y para el commit del usuario.

## Pruebas

```powershell
# Con los 5 servicios y el frontend levantados:
powershell -ExecutionPolicy Bypass -File scripts\regression.ps1
```

El script verifica salud, autenticación, validaciones, CRUD, programación,
viajes, protección de referencias, errores JSON y logout. Crea datos temporales
con un sufijo único y los elimina al terminar (`-KeepData` los conserva).

## Requisitos de entrega

- `vendor/`, `.env` y `composer.lock` **no** se versionan.
- Documentación de endpoints en el `README.md` y `endpoints.http` de cada
  servicio.
- Commits con el formato `Nombre: [descripción breve]`.
