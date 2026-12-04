<?php

use Psr\Http\Message\ServerRequestInterface as Request;

return function ($app) {
    $app->add(function (Request $request, $handler) use ($app) {
        $origin = $request->getHeaderLine('Origin') ?: '*';

        // El preflight se responde aquí mismo: así una ruta inexistente sigue
        // devolviendo 404 en lugar de 405 por el comodín OPTIONS.
        if (strtoupper($request->getMethod()) === 'OPTIONS') {
            $response = $app->getResponseFactory()->createResponse(200);
        } else {
            $response = $handler->handle($request);
        }

        return $response
            ->withHeader('Access-Control-Allow-Origin', $origin)
            ->withHeader('Access-Control-Allow-Headers', 'X-Requested-With, Content-Type, Accept, Origin, Authorization')
            ->withHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS')
            ->withHeader('Access-Control-Allow-Credentials', 'true');
    });
};
