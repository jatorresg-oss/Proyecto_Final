# Frontend LogiTrans Express

Aplicación web del sistema **LogiTrans Express**: control de rutas y transporte
de carga. Desarrollada con HTML5, CSS3 y JavaScript Vanilla (sin frameworks ni
jQuery).

Vive dentro del repositorio único del proyecto, en la carpeta `frontend/`. La
documentación general y los microservicios están en el `README.md` de la raíz.

## Estructura

```
frontend/
├─ index.html               Inicio de sesión
├─ pages/
│  ├─ dashboard.html        Panel operativo con contadores y salidas activas
│  ├─ conductores.html      ABM de conductores, filtros y estados
│  ├─ vehiculos.html        ABM de vehículos, filtros y estados
│  ├─ rutas.html            ABM de rutas, filtros y tiempos estimados
│  ├─ programacion.html     Programación de viajes
│  ├─ viajes.html           Listado de viajes y filtros
│  └─ viaje-detalle.html    Detalle, novedades e historial del viaje
├─ css/
│  └─ styles.css            Tema pixel y estilos compartidos
├─ fonts/
│  └─ Minecraft.ttf         Tipografía pixel de marca y títulos
├─ js/
│  ├─ api.js                Servicios, fetch centralizado y contratos por recurso
│  ├─ auth.js               Manejo del token y de la sesión
│  ├─ login.js              Formulario de inicio de sesión
│  ├─ dashboard.js          Panel posterior al login
│  ├─ ui.js                 Utilidades compartidas (mensajes, badges, tablas)
│  ├─ conductores.js        Listado, formulario y acciones de conductores
│  ├─ vehiculos.js          Listado, formulario y acciones de vehículos
│  ├─ rutas.js              Listado, formulario, filtros y tiempos de rutas
│  ├─ programacion.js       Catálogos, filtros, alta, reprogramación y cancelación
│  ├─ viajes.js             Listado de viajes con filtros y catálogos
│  └─ viaje-detalle.js      Operaciones, novedades e historial del viaje
└─ README.md
```

## Ejecución

```powershell
cd frontend
C:\xampp\php\php.exe -S 127.0.0.1:5501
```

Luego abrir <http://127.0.0.1:5501>. También se puede servir desde Apache
copiando la carpeta a `C:\xampp\htdocs`.

## Tema visual pixel

La interfaz usa una estética pixel inspirada en `Examen_Prueba`:

- Fuente **Minecraft** (`fonts/Minecraft.ttf`) para marca, títulos, navegación y
  botones; fuente de sistema para tablas, formularios y textos largos.
- Un color de acento y un fondo propio por módulo (`module-panel`,
  `module-conductores`, `module-vehiculos`, `module-rutas`,
  `module-programacion`, `module-viajes`), aplicados con `body.module-*`.
- Barra superior y contenido centrados en un contenedor de ancho máximo
  (`.topbar-inner` y `.container`, 1180 px).
- Marca «LogiTrans Express» con subtítulo «Logística de Transporte» y distintivo
  **LT** blanco con letras oscuras.
- Interlineado ampliado (`--pixel-line`) para evitar solapamientos de la fuente
  Minecraft.

## Servicios que consume

| Servicio | URL base | Módulo |
|---|---|---|
| ms-auth | http://127.0.0.1:8001 | Autenticación |
| ms-conductores | http://127.0.0.1:8002 | Conductores |
| ms-vehiculos | http://127.0.0.1:8003 | Vehículos |
| ms-rutas | http://127.0.0.1:8004 | Rutas y programación |
| ms-viajes | http://127.0.0.1:8005 | Viajes y seguimiento |

Todos los servicios trabajan sobre la misma base de datos `logitrans`.

## Autenticación

El token se guarda en `sessionStorage` (`logitrans.token`) y se envía en la
cabecera `Authorization: Bearer <token>`.

Flujo implementado:

1. `login.js` envía `POST /login` a ms-auth con `{ usuario, password }` y guarda
   `{ token, user }`.
2. Al entrar al panel, `dashboard.js` llama a `GET /validate`; si falla, limpia
   la sesión y devuelve al login.
3. `apiRequest()` detecta cualquier `401`, limpia la sesión y redirige al login.
4. El botón «Cerrar sesión» llama a `POST /logout` para invalidar el token en la
   base de datos antes de limpiar `sessionStorage`.

## Módulo de conductores (Día 5)

Página `pages/conductores.html`, accesible desde la tarjeta «Conductores» del
panel. Usa `GET /conductores` (con filtros `documento`, `licencia` y `estado`),
`GET /conductores/{id}`, `POST /conductores`, `PUT /conductores/{id}`,
`PATCH /conductores/{id}/estado` y `DELETE /conductores/{id}` de ms-conductores.

Incluye tabla con badges de estado, buscador, formulario de alta/edición,
cambio rápido de estado y eliminación con confirmación. Las reglas de
validación se repiten en `conductores.js` y en `ConductoresController.php`; la
respuesta del backend (incluidos los errores 409/422) se muestra al usuario.
Toda la sesión se valida antes de cargar la página y cualquier `401` devuelve
al login.

## Módulo de vehículos (Día 7)

Página `pages/vehiculos.html`, accesible desde la tarjeta «Vehículos» del panel
y desde la navegación superior de conductores. Usa `GET /vehiculos` (filtros
`placa`, `tipo` y `estado`), `GET /vehiculos/{id}`, `POST /vehiculos`,
`PUT /vehiculos/{id}`, `PATCH /vehiculos/{id}/estado` y `DELETE /vehiculos/{id}`
de ms-vehiculos.

Incluye tabla con badges de estado (incluido `mantenimiento`), buscador,
formulario de alta/edición, cambio rápido de estado y eliminación con
confirmación. Las reglas de validación se repiten en `vehiculos.js` y en
`VehiculosController.php`: placa única de 3 a 10 caracteres normalizada a
mayúsculas, capacidad mayor que 0 con máximo 2 decimales y estado dentro del
ENUM. El backend vuelve a validar y sus errores 409/422 se muestran al usuario.

### Refactor compartido

- `api.js` mantiene `apiRequest()` como único `fetch` y agrega `buildQuery()` y
  el objeto `Api` con los contratos de `auth`, `conductores`, `vehiculos`,
  `rutas` y `programaciones`.
- `ui.js` centraliza mensajes, badges, celdas, botones, filas vacías, fecha ISO,
  formato numérico y confirmaciones. Los cuatro módulos lo usan.

## Módulo de rutas (Día 9)

Página `pages/rutas.html`, accesible desde la tarjeta «Rutas» del panel y desde
la navegación superior de conductores y vehículos. Usa `GET /rutas` (filtros
`ciudad`, `origen`, `destino` y `tiempo`), `GET /rutas/buscar`,
`GET /rutas/ciudad/{ciudad}`, `GET /rutas/tiempos`, `GET /rutas/{id}`,
`POST /rutas`, `PUT /rutas/{id}` y `DELETE /rutas/{id}` de ms-rutas.

Incluye tabla con distancia formateada, observaciones y botones de
alta/edición/eliminación con confirmación; filtros combinables; y un panel
«Ver tiempos estimados» que consume `GET /rutas/tiempos` (4 columnas). Las
reglas de validación se repiten en `rutas.js` y en `RutasController.php`:
origen/destino obligatorios de 2 a 100 caracteres, distancia > 0 con máximo 2
decimales y tiempo estimado de hasta 50 caracteres. El backend revalida y sus
errores 409/422 se muestran al usuario.

## Módulo de programación (Día 11)

Página `pages/programacion.html`, accesible desde la tarjeta «Programación» del
panel y desde la navegación superior. Usa `GET /programaciones` (filtros
`conductor_id`, `vehiculo_id`, `ruta_id`, `estado` y `fecha`),
`GET /programaciones/{id}`, `POST /programaciones`, `PUT /programaciones/{id}`,
`PATCH /programaciones/{id}` y `DELETE /programaciones/{id}` de ms-rutas.

Los filtros de conductor, vehículo y ruta son listas de selección que se llenan
con todos los registros de los catálogos (no solo los disponibles), para cumplir
la búsqueda por conductor, vehículo y ruta sin escribir IDs. En el formulario,
los `<select>` se llenan en paralelo con los conductores y vehículos
`disponibles` y con todas las rutas; muestran como ayuda la licencia y el
teléfono del conductor, la capacidad del vehículo y la distancia/tiempo de la
ruta. Al reprogramar se conserva el recurso actual aunque ya no esté disponible
en el catálogo, para no perder el valor; el backend vuelve a validarlo.

Incluye tabla con badges de los cinco estados, filtros combinables, alta,
reprogramación y cancelación (solo desde `programado`/`retrasado`). En los
viajes `finalizado`/`cancelado` se ofrecen dos acciones adicionales:

- **Reprogramar:** abre el formulario con el mismo conductor, vehículo y ruta y
  guarda una **nueva programación** (`POST`), dejando el viaje original como
  historial.
- **Eliminar:** borra definitivamente la programación y su historial
  (`DELETE`); la confirmación advierte que no se puede deshacer.

Las reglas de validación se repiten en `programacion.js` y en
`ProgramacionesController.php`: campos obligatorios, IDs válidos, fecha de
salida no anterior a hoy en el alta, llegada no anterior a la salida y hora
`HH:MM`. Los errores 409/422 del backend se muestran al usuario. El contrato
completo está en [`docs/contrato-programacion.md`](../docs/contrato-programacion.md).

## Módulo de viajes y seguimiento (Día 13)

Páginas `pages/viajes.html` y `pages/viaje-detalle.html`, accesibles desde la
tarjeta «Viajes» del panel y desde la navegación superior de todos los módulos.
Consume ms-viajes (8005): `GET /viajes` (filtros `conductor_id`, `vehiculo_id`,
`ruta_id`, `estado` y `fecha`), `GET /viajes/{id}`, `GET /viajes/{id}/historial`,
`POST /viajes/{id}/iniciar`, `PATCH /viajes/{id}/estado`,
`POST /viajes/{id}/novedades` y `POST /viajes/{id}/finalizar`.

El listado muestra badges de los cinco estados, filtros con listas de selección
para conductor, vehículo y ruta, y un único enlace «Ver detalle» por viaje. La
pantalla de detalle muestra la programación con nombres de
conductor/vehículo/ruta (tomados de sus microservicios), permite iniciar,
finalizar o cancelar el viaje, aplicar una transición de estado y registrar
novedades con cambio de estado opcional. Si el viaje está `finalizado` o
`cancelado`, el detalle ofrece «Reprogramar» (crea una nueva programación con los
mismos recursos y conserva la original como historial) y «Eliminar» (borra la
programación y su historial previa confirmación). Debajo presenta el historial
cronológico con fecha, hora, estado y novedad.

Las acciones de reprogramación y eliminación de viajes cerrados están **solo** en
el detalle; el listado es de consulta.

Los botones y los `<select>` se ajustan al estado actual: las transiciones
terminales ocultan las acciones y el formulario de novedades; `finalizado` solo
se ofrece si existe un seguimiento `en_transito`. Las validaciones de cliente
repiten las reglas de `ViajesController.php` (novedad obligatoria de hasta 1000
caracteres, transiciones permitidas y viaje iniciado) y los errores 404/409/422
del backend se muestran al usuario.

## Panel operativo e integración (Día 14)

`pages/dashboard.html` es el punto de entrada después del login. Además de los
accesos a los módulos, muestra:

- **Contadores en vivo** de conductores (disponibles, en ruta, inactivos),
  vehículos (disponibles, en ruta, mantenimiento), rutas y kilómetros
  registrados, viajes activos y novedades de seguimiento.
- **Salidas activas**: hasta cinco viajes en estado `programado`, `en_transito`
  o `retrasado`, ordenados por fecha y hora, con enlace directo al detalle para
  iniciar, registrar novedades o finalizar.
- **Badges de los módulos** con los conteos reales de cada microservicio.

Los cinco servicios se consultan en paralelo con `Promise.allSettled`; si uno
falla, el panel sigue mostrando el resto y avisa qué servicio no respondió. El
botón «Actualizar» vuelve a consultar todo sin recargar la página. El flujo
completo y las pruebas ejecutadas se documentan en
[`docs/flujo-integracion.md`](../docs/flujo-integracion.md).

La integración corrigió una condición de carrera: programación, viajes y detalle
cargan primero los catálogos de conductores/vehículos/rutas y después el
listado, de modo que los nombres aparecen resueltos desde la primera pintada.

## Estado del proyecto

- **Día 1:** estructura del proyecto, estilos base, capa de acceso a la API y
  manejo de sesión.
- **Día 2:** reubicación dentro del repositorio único y datos de prueba.
- **Día 3:** login operativo, validación de sesión y cierre de sesión real.
- **Día 5:** módulo completo de conductores en el frontend.
- **Día 7:** frontend de vehículos y capas compartidas `api.js`/`ui.js`.
- **Día 9:** frontend de rutas y diseño del contrato de programación.
- **Día 11:** frontend de programación con catálogos dinámicos, filtros, alta,
  reprogramación, cancelación y badges de estado.
- **Día 13:** frontend de viajes: listado filtrable y detalle con acciones,
  novedades e historial de seguimiento.
- **Día 14:** panel con contadores en vivo, salidas activas y tolerancia a fallos
  parciales; integración de programación → viajes → detalle con catálogos
  cargados antes de pintar las tablas.
- **Día 15:** QA visual de todos los módulos contra las validaciones del PDF;
  mensajes de error del contrato JSON (`{ "message": "..." }`) mostrados al
  usuario y ajustes de textos/badges. Matriz de verificación en
  [`docs/qa-validaciones.md`](../docs/qa-validaciones.md).
- **Día 16:** verificación de regresión del frontend junto al script
  [`scripts/regression.ps1`](../scripts/regression.ps1) (121 comprobaciones) y
  catálogo de endpoints en [`docs/endpoints.md`](../docs/endpoints.md).

## Pruebas y QA

La regresión HTTP cubre los cinco servicios y el flujo completo
(login → programar → iniciar → novedad → estado → finalizar). Se ejecuta con los
servicios y el frontend levantados:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\regression.ps1
```

El resultado esperado es `121 correctas, 0 fallidas`. El detalle de qué se
verifica (validaciones del PDF, códigos 400/401/404/409/422, contrato JSON de
errores y CORS) está en
[`docs/qa-validaciones.md`](../docs/qa-validaciones.md); el catálogo completo de
la API, en [`docs/endpoints.md`](../docs/endpoints.md).
