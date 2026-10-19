<?php

use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\CatalogController;
use App\Http\Controllers\Api\DeviceNotificationController;
use App\Http\Controllers\Api\LicenseController;
use App\Http\Controllers\Api\QuotaController;
use App\Http\Middleware\LegacyRequestPolicy;
use Illuminate\Support\Facades\Route;

$authRoutes = static function (): void {
    Route::middleware(LegacyRequestPolicy::class)->group(function (): void {
        Route::post('/api/login', [AuthController::class, 'login']);
        Route::get('/api/me', [AuthController::class, 'me']);
        Route::post('/api/logout', [AuthController::class, 'logout']);
    });
};

Route::domain(config('cronos.api_host'))->group(function () use ($authRoutes): void {
    Route::get('/api/health', fn () => response()->json(['ok' => true]));
    Route::get('/api/editais-premium-gratis', [CatalogController::class, 'index']);
    Route::get('/premium/{path}', [CatalogController::class, 'asset'])->where('path', '.*');
    $authRoutes();
    Route::middleware(LegacyRequestPolicy::class)->group(function (): void {
        Route::get('/api/premium/cota', [QuotaController::class, 'status']);
        Route::post('/api/premium/cota', [QuotaController::class, 'consume']);
        Route::get('/api/minha-licenca', [LicenseController::class, 'show']);
        Route::post('/api/minha-licenca', [LicenseController::class, 'register']);
        Route::get('/api/dispositivo/notificacoes-editais', [DeviceNotificationController::class, 'index']);
        Route::patch('/api/dispositivo/notificacoes-editais/{id}/lida', [DeviceNotificationController::class, 'read'])
            ->whereNumber('id');
    });
});

Route::domain(config('cronos.admin_host'))->group(function () use ($authRoutes): void {
    $authRoutes();
    Route::get('/', fn () => response()->file(resource_path('admin/index.html'), [
        'Content-Type' => 'text/html; charset=utf-8',
        'X-Content-Type-Options' => 'nosniff',
    ]));

    Route::get('/{asset}', function (string $asset) {
        if (! preg_match('~^(?:styles\.css|app\.js|vendor/[a-z0-9._/-]+\.(?:css|js|woff2?))$~D', $asset)
            || str_contains($asset, '..') || str_contains($asset, '//')) {
            abort(404);
        }

        $file = resource_path('admin/'.$asset);
        if (! is_file($file)) {
            abort(404);
        }

        $mime = match (pathinfo($file, PATHINFO_EXTENSION)) {
            'css' => 'text/css', 'js' => 'application/javascript',
            'woff' => 'font/woff', 'woff2' => 'font/woff2',
        };
        return response()->file($file, [
            'Content-Type' => $mime,
            'X-Content-Type-Options' => 'nosniff',
        ]);
    })->where('asset', '(?:styles\.css|app\.js|vendor/.+)');
});
