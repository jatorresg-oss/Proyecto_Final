# QA de validaciones y regresión — Días 15 y 16

Revisión de las validaciones obligatorias del enunciado, del contrato JSON y de
los flujos completos. Fecha de ejecución: **3 de diciembre de 2026**.

## 1. Método

1. Se contrastó cada requerimiento del PDF (`Ejercicio 3.docx.pdf`) con el
   código del backend y del frontend.
2. Se importó la base desde `db/logitrans.sql` (6 tablas + seeds).
3. Se levantaron los 5 microservicios y el frontend.
4. Se ejecutó `scripts/regression.ps1`, que hace más de 100 comprobaciones HTTP
   reales sobre los servicios (no mocks), crea datos temporales con un sufijo
   único y los elimina en el `finally`.

```powershell
powershell -ExecutionPolicy Bypass -File scripts\import-db.ps1
powershell -ExecutionPolicy Bypass -File scripts\start-all.ps1
powershell -ExecutionPolicy Bypass -File scripts\health-check.ps1
powershell -ExecutionPolicy Bypass -File scripts\regression.ps1
```

## 2. Resultado global

| Métrica | Resultado |
|---|---|
| Comprobaciones ejecutadas | **112** |
| Correctas | **112** |
| Fallidas | **0** |
| Código de salida | **0** |
| Datos temporales | Eliminados al finalizar |

Salida final:

```
=========================================================
 Resultado: 112 correctas, 0 fallidas
=========================================================
Regresion completada sin fallos.
```

## 3. Matriz de validaciones del PDF

### 3.1 Autenticación (8.1)

| Requerimiento | Implementación | Prueba de regresión | Estado |
|---|---|---|---|
| Login con usuario o correo y contraseña | `AuthController::login`, `AuthRepository` | `POST /login con admin -> 200`, `POST /login con correo -> 200` | OK |
| Generar token simple y activar sesión | `bin2hex(random_bytes(32))`, `sesion_activa = 1` | `El login devuelve token de 64 caracteres` | OK |
| Credenciales incorrectas | 401 `{ message }` | `POST /login con clave incorrecta -> 401` | OK |
| Logout invalida el token | `token = NULL`, `sesion_activa = 0` | `POST /logout -> 200`, `GET /validate después del logout -> 401` | OK |
| Validar existencia del token y sesión | `app/Middlewares/auth.php` en los 5 servicios | `GET ... sin token -> 401` (6 recursos) y `Token inválido -> 401` | OK |
| Usuario inactivo | 403 en login | Revisado en código (`AuthController`); el seed no incluye usuarios inactivos | OK |

### 3.2 Conductores (8.2)

| Requerimiento | Implementación | Prueba de regresión | Estado |
|---|---|---|---|
| Crear con todos los campos | `POST /conductores` | `Crear conductor válido -> 201` | OK |
| Editar datos, licencia y estado | `PUT`/`PATCH`, `PATCH /estado` | `Editar conductor -> 200`, `Cambiar conductor a disponible -> 200` | OK |
| Listar y buscar por documento | `GET /conductores?documento=` | `Buscar conductor por documento -> 200` + coincidencia | OK |
| Buscar por licencia y estado | `?licencia=`, `?estado=` y `/estado/{estado}` | `Filtro de estado inválido -> 422`; búsquedas manuales en `endpoints.http` | OK |
| Estados disponible / en_ruta / inactivo | ENUM + `ConductoresController` | `Cambiar conductor a inactivo -> 200` | OK |
| Documento y licencia no duplicados | Validación PHP + `UNIQUE` | `Documento duplicado -> 409` | OK |
| Fecha de vencimiento válida | Formato y no vencida al crear | `Crear conductor con licencia vencida -> 422` | OK |
| Correo válido | Filtro de formato | `Crear conductor con correo inválido -> 422` | OK |
| Campos obligatorios | Validación backend | `Crear conductor sin campos -> 422` | OK |
| Eliminar solo si no tiene viajes | Verificación en `programaciones_viajes` | `Eliminar conductor con programaciones -> 409` | OK |

### 3.3 Vehículos (8.3)

| Requerimiento | Implementación | Prueba de regresión | Estado |
|---|---|---|---|
| Crear con todos los campos | `POST /vehiculos` | `Crear vehículo válido -> 201` | OK |
| Editar capacidad, estado e información | `PUT`/`PATCH`, `PATCH /estado` | `Editar capacidad del vehículo -> 200` | OK |
| Listar y buscar por placa | `GET /vehiculos?placa=` | `Buscar vehículo por placa -> 200` + coincidencia | OK |
| Buscar por estado y tipo | `?estado=`, `?tipo=` y `/tipo/{tipo}` | `Buscar vehículos por tipo -> 200` | OK |
| Estados disponible / en_ruta / mantenimiento / inactivo | ENUM + controlador | `Cambiar vehículo a mantenimiento -> 200` | OK |
| Placa no duplicada | Validación PHP + `UNIQUE` | `Placa duplicada -> 409` | OK |
| Capacidad mayor que cero | Validación numérica y decimales | `Crear vehículo con capacidad 0 -> 422` | OK |
| Eliminar solo si no tiene viajes | Verificación en `programaciones_viajes` | `Eliminar vehículo con programaciones -> 409` | OK |

### 3.4 Rutas (8.4.1)

| Requerimiento | Implementación | Prueba de regresión | Estado |
|---|---|---|---|
| Crear ruta completa | `POST /rutas` | `Crear ruta válida -> 201` | OK |
| Editar distancia, tiempo y observaciones | `PUT`/`PATCH` | `Editar distancia de la ruta -> 200` | OK |
| Listar y buscar por ciudad | `GET /rutas?ciudad=` y `/ciudad/{ciudad}` | `Buscar rutas por ciudad -> 200` + `/rutas/ciudad/{ciudad} -> 200` | OK |
| Consultar tiempos estimados | `GET /rutas/tiempos` | `GET /rutas/tiempos -> 200` + coincidencia | OK |
| Rutas no duplicadas (origen + destino) | Validación PHP sin distinguir mayúsculas | `Ruta duplicada (sin distinguir mayúsculas) -> 409` | OK |
| Distancia mayor que cero | Validación numérica | `Crear ruta con distancia 0 -> 422` | OK |
| Eliminar solo si no tiene viajes | Verificación en `programaciones_viajes` | `Eliminar ruta con programaciones -> 409` | OK |

### 3.5 Programación de viajes (8.4.2)

| Requerimiento | Implementación | Prueba de regresión | Estado |
|---|---|---|---|
| Programar conductor, vehículo, ruta, fechas, hora y observaciones | `POST /programaciones` | `Programar viaje válido -> 201` | OK |
| Listar y filtrar por conductor, vehículo, estado y fecha | `GET /programaciones` con 5 filtros | `Filtrar programaciones por conductor -> 200` + coincidencia | OK |
| Reprogramar fechas, conductor, vehículo y observaciones | `PUT`/`PATCH` | `Reprogramar viaje -> 200` | OK |
| No usar vehículo en mantenimiento | Revalidación contra la base compartida | `Programar con vehículo en mantenimiento -> 409` | OK |
| No usar conductor inactivo | Revalidación contra la base compartida | `Programar con conductor inactivo -> 409` | OK |
| Validar disponibilidad (sin solapamiento) | Consulta por conductor/vehículo y fecha | `Programación solapada en la misma fecha -> 409` | OK |
| Referencias existentes | Verificación de conductor/vehículo/ruta | `Programar con conductor inexistente -> 422` | OK |
| Fechas coherentes | Salida no pasada y llegada ≥ salida | `Programar con fecha pasada -> 422`, `Llegada anterior a la salida -> 422` | OK |
| Cancelar sin borrar historial | `PATCH { "estado": "cancelado" }` | `Cancelar programación -> 200`, `Reprogramar una programación cancelada -> 409` | OK |
| Los estados operativos son de ms-viajes | Transiciones `en_transito`/`finalizado` rechazadas | `ms-rutas rechaza estados gestionados por ms-viajes -> 409` | OK |

### 3.6 Viajes y seguimiento (8.5)

| Requerimiento | Implementación | Prueba de regresión | Estado |
|---|---|---|---|
| Iniciar viaje programado | `POST /viajes/{id}/iniciar` | `Iniciar viaje -> 200`, `El viaje queda en tránsito` | OK |
| Actualizar estado | `PATCH /viajes/{id}/estado` con transiciones | `Transición retrasado -> en_transito -> 200` | OK |
| Registrar retrasos, incidentes, observaciones y cambios | `POST /viajes/{id}/novedades` | `Registrar novedad y pasar a retrasado -> 201` | OK |
| Finalizar viaje | `POST /viajes/{id}/finalizar` | `Finalizar viaje iniciado -> 200`, `El viaje queda finalizado` | OK |
| Estados programado/en_transito/retrasado/finalizado/cancelado | ENUM y transiciones | Transiciones inválidas -> 409; cancelación -> 200 | OK |
| Historial, novedades y estados | `GET /viajes/{id}/historial` | `GET historial del viaje -> 200` + 3 seguimientos | OK |
| Consultar seguimientos con filtros | `GET /seguimientos?programacion_viaje_id=&estado=&fecha=` | `GET /seguimientos filtrado por viaje -> 200` y por estado -> 200 | OK |
| No iniciar viajes cancelados | Validación de estado | `Iniciar un viaje cancelado -> 409` | OK |
| No finalizar viajes no iniciados | `assertIniciado` (seguimiento `en_transito`) | `Finalizar un viaje no iniciado -> 409` | OK |
| Validar existencia de la programación | `find()` con 404 | `GET viaje inexistente -> 404` | OK |
| Novedad obligatoria y límite | 1 a 1000 caracteres | `Novedad vacía -> 422`, `Novedad de más de 1000 caracteres -> 422` | OK |

## 4. Contrato JSON y errores globales

| Caso | Resultado esperado | Prueba | Estado |
|---|---|---|---|
| Ruta inexistente | 404 `{ message }` | `Ruta inexistente -> 404 JSON` | OK |
| Método no permitido | 405 `{ message }` | `Método no permitido -> 405 JSON` | OK |
| JSON mal formado | 400 `{ message }` | `JSON mal formado -> 400 JSON` | OK |
| Token ausente/inválido | 401 `{ message }` | 7 comprobaciones de autenticación | OK |
| Duplicados | 409 `{ message }` | Conductores, vehículos y rutas | OK |
| Datos inválidos | 422 `{ message }` | Toda la matriz anterior | OK |

El detalle técnico de los 500 se registra en el log del servidor; al cliente solo
se devuelve el mensaje genérico (se eliminó la fuga de SQL que exponía
`UsuariosRepository`).

## 5. Frontend

| Requerimiento (sección 9) | Implementación | Evidencia |
|---|---|---|
| Consumir APIs con `fetch` | `frontend/js/api.js` (`apiRequest`) | Única capa de red |
| Formularios dinámicos | Módulos de conductores, vehículos, rutas, programación y viajes | Renderizado dinámico de tablas, selects y formularios |
| Mensajes de éxito y error | `UI.mostrarMensaje` | Se muestran los `message` del backend |
| Autenticación y token | `auth.js` + `sessionStorage` | Guard en todas las páginas |
| Navegación entre módulos | Nav superior y tarjetas del panel | 7 páginas enlazadas |
| Validación básica en cliente | Validaciones replicadas por módulo | Se repiten en backend |
| Estados visuales | Badges de conductores, vehículos, rutas, programación y viajes | `styles.css` + `UI.crearBadge` |

En el Día 14 se renderizaron las 7 páginas con Chrome headless y se verificó el
flujo programar → iniciar → novedad → estado → finalizar (ver
[`flujo-integracion.md`](flujo-integracion.md)).

## 6. Correcciones aplicadas durante el QA (Días 15-16)

1. **404 vs 405 en rutas inexistentes.** El comodín `OPTIONS /{routes:.+}` de
   CORS hacía que cualquier `GET` desconocido respondiera 405. Ahora el preflight
   se atiende en el middleware antes del routing y las rutas inexistentes
   devuelven 404 JSON.
2. **Inicio por `PATCH /estado`.** Pasar de `programado` a `en_transito` no
   dejaba seguimiento y luego `finalizar` respondía 409. Ahora esa transición
   registra `Viaje iniciado.` (igual que `POST /iniciar`).
3. **Fuga de detalle SQL.** `UsuariosRepository` incluía `error` con el mensaje
   de la excepción en los 500; se eliminó.
4. **Documentación desactualizada.** Se corrigió
   `GET /viajes/{id}/seguimiento` → `/historial`, las fechas fijas de
   `ms-rutas/endpoints.http`, el caso de viaje cancelado en
   `ms-viajes/endpoints.http`, las comprobaciones sin token de `db/README.md` y
   los `db/README.md` de los servicios.
5. **Ruido en las respuestas.** Se eliminó el `use Throwable;` de
   `json_errors.php`, que emitía un warning de PHP antes del JSON.

## 7. Observaciones

- MySQL debe estar iniciado antes de importar o probar; si no, los listados
  devuelven 500 con mensaje genérico.
- `scripts\regression.ps1` usa PowerShell 5.1 y crea datos con un sufijo único;
  se puede repetir sin dejar residuos (salvo con `-KeepData`).
- No se versionan `vendor/`, `.env` ni `composer.lock`.
