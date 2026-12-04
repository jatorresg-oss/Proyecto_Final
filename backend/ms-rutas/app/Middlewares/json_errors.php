<?php

use Psr\Http\Message\ResponseInterface as Response;
use Psr\Http\Message\ServerRequestInterface as Request;
use Slim\App;
use Slim\Exception\HttpException;
use Slim\Middleware\ErrorMiddleware;

/**
 * Garantiza el contrato JSON tambiÃ©n fuera de los controladores.
 *
 * Slim responde HTML por defecto en rutas inexistentes, mÃ©todos no permitidos
 * o cuerpos JSON mal formados. Este manejador convierte esos casos (y cualquier
 * excepciÃ³n no controlada) en { "message": "..." } con el cÃ³digo correcto.
 */
return function (ErrorMiddleware $errorMiddleware, App $app): void {
    $errorMiddleware->setDefaultErrorHandler(
        function (
            Request $request,
            Throwable $exception,
            bool $displayErrorDetails = false,
            bool $logErrors = true,
            bool $logErrorDetails = true
        ) use ($app): Response {
            $status = $exception instanceof HttpException ? (int) $exception->getCode() : 500;

            $mensajes = [
                400 => 'Solicitud invÃ¡lida: revise el cuerpo JSON enviado.',
                404 => 'Ruta no encontrada.',
                405 => 'MÃ©todo no permitido para esta ruta.',
                415 => 'Tipo de contenido no soportado.',
                500 => 'OcurriÃ³ un error inesperado en el servicio.',
            ];

            if (isset($mensajes[$status])) {
                $message = $mensajes[$status];
            } elseif ($status >= 400 && $status < 500) {
                $message = $exception->getMessage();
            } else {
                $message = $mensajes[500];
            }

            $response = $app->getResponseFactory()->createResponse($status);
            $payload = json_encode(['message' => $message], JSON_UNESCAPED_UNICODE);
            $response->getBody()->write(
                $payload === false ? '{"message":"OcurriÃ³ un error inesperado en el servicio."}' : $payload
            );

            return $response->withHeader('Content-Type', 'application/json; charset=utf-8');
        }
    );
};
