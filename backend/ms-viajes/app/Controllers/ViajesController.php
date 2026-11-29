<?php

namespace App\Controllers;

use App\Models\ProgramacionViaje;
use Illuminate\Database\Eloquent\Collection;
use InvalidArgumentException;

/**
 * Base del módulo de viajes (Día 11).
 *
 * `programaciones_viajes` la crea ms-rutas, pero está en la base compartida
 * `logitrans`: ms-viajes la consulta directamente, sin comunicación HTTP con
 * ningún otro microservicio. Iniciar, cambiar estado, registrar novedades y
 * finalizar se agregará en el Día 12; hoy solo se expone la lectura.
 */
class ViajesController
{
    /** Listado general o filtrado por conductor, vehículo, ruta, estado y fecha. */
    public function all(array $filters = []): Collection
    {
        $query = ProgramacionViaje::query();

        foreach (['conductor_id', 'vehiculo_id', 'ruta_id'] as $field) {
            $value = trim((string) ($filters[$field] ?? ''));
            if ($value !== '') {
                $query->where($field, (int) $value);
            }
        }

        $estado = trim((string) ($filters['estado'] ?? ''));
        if ($estado !== '') {
            $query->where('estado', $estado);
        }

        $fecha = trim((string) ($filters['fecha'] ?? ''));
        if ($fecha !== '') {
            $query->whereDate('fecha_salida', $fecha);
        }

        return $query->orderByDesc('fecha_salida')->orderBy('id')->get();
    }

    /** Obtiene el viaje programado o responde 404 si no existe. */
    public function find(int $id): ProgramacionViaje
    {
        $programacion = ProgramacionViaje::find($id);

        if (!$programacion) {
            throw new InvalidArgumentException('Programación no encontrada.', 404);
        }

        return $programacion;
    }
}
