# Base de datos

Este microservicio trabaja con la base **logitrans**, compartida por los cinco
servicios del proyecto. El esquema y los datos de prueba sí están versionados en
`db/logitrans.sql` (raíz del repositorio).

## Importación

Desde la raíz del repositorio:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\import-db.ps1
```

También se puede importar `db/logitrans.sql` desde phpMyAdmin.

1. Verificar que las tablas coincidan con los modelos de `app/Models`.
2. Copiar `.env.example` a `.env` y ajustar las credenciales si es necesario.
3. Los listados requieren `Authorization: Bearer <token>`; solo `/health` es
   público.
