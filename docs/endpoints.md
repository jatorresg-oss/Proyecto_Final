# Catálogo de endpoints — LogiTrans Express

Documento centralizado de la API REST del proyecto (Día 16). Cada servicio
mantiene además su propio `README.md` y `endpoints.http` con ejemplos
ejecutables.

## 1. Servicios y puertos

| Servicio | URL base | Tablas que administra |
|---|---|---|
| ms-auth | http://127.0.0.1:8001 | `usuarios` |
| ms-conductores | http://127.0.0.1:8002 | `conductores` |
| ms-vehiculos | http://127.0.0.1:8003 | `vehiculos` |
| ms-rutas | http://127.0.0.1:8004 | `rutas`, `programaciones_viajes` |
| ms-viajes | http://127.0.0.1:8005 | `seguimientos_viajes`, actualiza el `estado` de `programaciones_viajes` |
| frontend | http://127.0.0.1:5501 | — |

Todos los servicios comparten la base `logitrans` y responden
`Content-Type: application/json`.

## 2. Autenticación

- `POST /login` y `GET /health` son públicos.
- El resto exige `Authorization: Bearer <token>`.
- El token se valida directamente en `usuarios` (`token = ? AND sesion_activa = 1`),
  sin comunicación HTTP entre microservicios.
- El token dura hasta `POST /logout` (o hasta que otro login lo reemplace).

```http
POST http://127.0.0.1:8001/login
Content-Type: application/json

{ "usuario": "admin", "password": "admin123" }
```

Respuesta `200`:

```json
{
  "token": "64 caracteres hexadecimales",
  "user": {
    "id": 1,
    "nombre": "Administrador General",
    "correo": "admin@logitrans.com",
    "usuario": "admin",
    "rol": "administrador"
  }
}
```

Usuario de prueba: `admin` / `admin123` y `logistica` / `logistica123`.

## 3. Formato de errores

Todas las respuestas de error (incluidas rutas inexistentes, métodos no
permitidos y JSON mal formado) usan:

```json
{ "message": "Descripción en español." }
```

| Código | Uso |
|---|---|
| 400 | Cuerpo JSON inválido o mal formado |
| 401 | Token ausente, inválido o sesión cerrada |
| 403 | Usuario inactivo (solo login) |
| 404 | Recurso o ruta inexistente |
| 405 | Método no permitido para una ruta existente |
| 409 | Duplicado, recurso no disponible o transición no permitida |
| 422 | Datos inválidos (obligatorios, formato, ENUM) |
| 500 | Error interno o de base de datos (sin detalle SQL) |

## 4. ms-auth (8001)

| Método | Ruta | Auth | Descripción |
|---|---|---|---|
| GET | `/health` | No | Estado del servicio |
| POST | `/login` | No | Inicia sesión con `usuario` o `correo` |
| GET | `/validate` | Sí | Verifica token, sesión y usuario activo |
| POST | `/logout` | Sí | Invalida el token (`token = NULL`, `sesion_activa = 0`) |
| GET | `/usuarios` | Sí | Listado de usuarios (sin `contrasena` ni `token`) |

- Login correcto: `200` con `{ token, user }`.
- Credenciales incorrectas: `401` `{ "message": "Credenciales incorrectas." }`.
- Usuario inactivo: `403`.
- `/validate` correcto: `200` con `{ "valid": true, "user": {...} }`.
- `/logout` correcto: `200` `{ "message": "Sesión cerrada correctamente." }`.

## 5. ms-conductores (8002)

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/conductores` | Listado; filtros `?documento=&licencia=&estado=` |
| GET | `/conductores/buscar` | Alias del listado con los mismos filtros |
| GET | `/conductores/estado/{estado}` | Listado por estado |
| GET | `/conductores/{id}` | Detalle (`404` si no existe) |
| POST | `/conductores` | Crear (`201`) |
| PUT | `/conductores/{id}` | Editar todos los datos |
| PATCH | `/conductores/{id}` | Editar datos parciales |
| PATCH | `/conductores/{id}/estado` | Cambiar estado (`{ "estado": "..." }`) |
| DELETE | `/conductores/{id}` | Eliminar (`409` si tiene programaciones) |

Estados: `disponible`, `en_ruta`, `inactivo`.

Validaciones: campos obligatorios, longitudes, correo válido, `documento`,
`correo` y `numero_licencia` únicos (409), fecha de vencimiento en
`YYYY-MM-DD` y no vencida (422), estado dentro del ENUM (422).

## 6. ms-vehiculos (8003)

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/vehiculos` | Listado; filtros `?placa=&tipo=&estado=` |
| GET | `/vehiculos/buscar` | Alias del listado con los mismos filtros |
| GET | `/vehiculos/estado/{estado}` | Listado por estado |
| GET | `/vehiculos/tipo/{tipo}` | Listado por tipo |
| GET | `/vehiculos/{id}` | Detalle (`404` si no existe) |
| POST | `/vehiculos` | Crear (`201`) |
| PUT | `/vehiculos/{id}` | Editar todos los datos |
| PATCH | `/vehiculos/{id}` | Editar datos parciales |
| PATCH | `/vehiculos/{id}/estado` | Cambiar estado (`{ "estado": "..." }`) |
| DELETE | `/vehiculos/{id}` | Eliminar (`409` si tiene programaciones) |

Estados: `disponible`, `en_ruta`, `mantenimiento`, `inactivo`.

Validaciones: placa única (409) de 3 a 10 caracteres normalizada a mayúsculas,
`capacidad_carga` numérica mayor que 0 con máximo 2 decimales (422), estado
dentro del ENUM (422).

## 7. ms-rutas (8004)

### 7.1 Rutas

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/rutas` | Listado; filtros `?ciudad=&origen=&destino=&tiempo=` |
| GET | `/rutas/buscar` | Alias del listado con los mismos filtros |
| GET | `/rutas/ciudad/{ciudad}` | Coincidencia parcial en origen o destino |
| GET | `/rutas/tiempos` | Rutas con su tiempo estimado |
| GET | `/rutas/{id}` | Detalle (`404` si no existe) |
| POST | `/rutas` | Crear (`201`) |
| PUT | `/rutas/{id}` | Editar todos los datos |
| PATCH | `/rutas/{id}` | Editar datos parciales |
| DELETE | `/rutas/{id}` | Eliminar (`409` si tiene programaciones) |

Validaciones: ciudades obligatorias (2–100 caracteres), ruta duplicada
(origen + destino, sin distinguir mayúsculas) → 409, `distancia` mayor que 0
con máximo 2 decimales (422).

### 7.2 Programaciones de viajes

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/programaciones` | Listado; filtros `?conductor_id=&vehiculo_id=&ruta_id=&estado=&fecha=` |
| GET | `/programaciones/{id}` | Detalle (`404` si no existe) |
| POST | `/programaciones` | Programar (`201`, siempre nace `programado`) |
| PUT | `/programaciones/{id}` | Reprogramar todos los campos editables |
| PATCH | `/programaciones/{id}` | Reprogramación parcial o cancelación |
| DELETE | `/programaciones/{id}` | Eliminar un viaje `finalizado`/`cancelado` con su historial |

`DELETE` devuelve `200` con `{ message, id, seguimientos_eliminados }` y borra
primero los `seguimientos_viajes` en una transacción. Un viaje activo responde
`409`: debe cancelarse antes. Para reprogramar un viaje cerrado se crea una
nueva programación con `POST /programaciones` (mismos conductor, vehículo y
ruta), conservando el viaje original como historial.

Validaciones destacadas:

- Conductor/vehículo/ruta inexistentes → 422.
- Conductor `inactivo` o vehículo en `mantenimiento`/`inactivo` → 409.
- Solapamiento del conductor o vehículo en la misma `fecha_salida` → 409.
- `fecha_salida` en el pasado (solo cuando se envía) y llegada anterior a la
  salida → 422.
- Solo se reprograma desde `programado`/`retrasado` → 409.
- Los estados `en_transito` y `finalizado` se gestionan en ms-viajes → 409
  desde este servicio.

Contrato detallado: [`contrato-programacion.md`](contrato-programacion.md).

## 8. ms-viajes (8005)

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/viajes` | Listado; filtros `?conductor_id=&vehiculo_id=&ruta_id=&estado=&fecha=` |
| GET | `/viajes/{id}` | Detalle (`404` si no existe) |
| GET | `/viajes/{id}/historial` | `{ programacion, seguimientos }` en orden cronológico |
| POST | `/viajes/{id}/iniciar` | `programado`/`retrasado` → `en_transito`; cuerpo opcional `{ novedad }` |
| PATCH | `/viajes/{id}/estado` | Transición validada (`{ "estado": "..." }`) |
| POST | `/viajes/{id}/novedades` | `201`; inserta seguimiento y actualiza estado |
| POST | `/viajes/{id}/finalizar` | Solo si fue iniciado; cuerpo opcional `{ novedad }` |
| GET | `/seguimientos` | Listado; filtros `?programacion_viaje_id=&estado=&fecha=` |

Estados y transiciones:

```
programado  -> en_transito | retrasado | cancelado
en_transito -> retrasado | finalizado | cancelado
retrasado   -> en_transito | finalizado | cancelado
finalizado  -> (terminal)
cancelado   -> (terminal)
```

- Iniciar un viaje `cancelado` o `finalizado` → 409.
- Finalizar un viaje no iniciado → 409 (se exige un seguimiento `en_transito`).
- Pasar a `en_transito` con `PATCH /estado` registra `Viaje iniciado.` y equivale
  a `POST /iniciar`.
- Registrar novedad exige `novedad` de 1 a 1000 caracteres (422); los estados
  terminales rechazan novedades (409).
- Una programación inexistente responde `404`, también en los cambios de estado.

## 9. Prueba rápida

Con los cinco servicios levantados y la base importada:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\regression.ps1
```

El script ejecuta más de 100 comprobaciones HTTP (salud, autenticación,
validaciones, CRUD, programación, viajes, protección de referencias, errores
JSON y logout), crea datos temporales con un sufijo único y los elimina al
finalizar.
