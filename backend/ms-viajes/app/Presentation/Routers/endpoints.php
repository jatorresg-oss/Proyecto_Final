<?php

use App\Presentation\Repositories\SeguimientosRepository;
use App\Presentation\Repositories\ViajesRepository;
use Slim\App;
use Slim\Routing\RouteCollectorProxy;

return function (App $app) {
    $auth = require __DIR__ . '/../../Middlewares/auth.php';

    // Todos los recursos requieren token Bearer; /health queda público.
    $app->group('', function (RouteCollectorProxy $group) {
        // Base de viajes (Día 11): lectura de programaciones de la base compartida.
        $group->get('/viajes', [ViajesRepository::class, 'all']);
        $group->get('/viajes/{id}', [ViajesRepository::class, 'show']);

        // Verificación de conexión con la tabla de seguimientos.
        $group->get('/seguimientos', [SeguimientosRepository::class, 'all']);
    })->add($auth);
};
