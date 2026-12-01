<?php

use App\Http\Controllers\Admin\CandidatesController;
use App\Http\Controllers\Admin\EditaisController;
use App\Http\Controllers\Admin\LeadsController;
use App\Http\Controllers\Admin\NotificationsController;
use App\Http\Controllers\Admin\SettingsController;
use App\Http\Controllers\Admin\UsersController;
use App\Http\Controllers\Api\AccountController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\CatalogController;
use App\Http\Controllers\Api\CorrectionController;
use App\Http\Controllers\Api\DeviceNotificationController;
use App\Http\Controllers\Api\LeadController;
use App\Http\Controllers\Api\LicenseController;
use App\Http\Controllers\Api\QuotaController;
use App\Http\Controllers\Api\RankingController;
use App\Http\Middleware\LegacyRequestPolicy;
use App\Http\Middleware\RequireAdmin;
use Illuminate\Support\Facades\Route;

$authRoutes = static function (): void {
    Route::middleware(LegacyRequestPolicy::class)->group(function (): void {
        Route::post('/api/login', [AuthController::class, 'login']);
        Route::get('/api/me', [AuthController::class, 'me']);
        Route::post('/api/logout', [AuthController::class, 'logout']);
        Route::delete('/api/minha-conta', [AccountController::class, 'destroy']);
    });
    // Textos legais públicos nos dois domínios (#49).
    foreach (['privacidade', 'termos', 'excluir-conta'] as $page) {
        Route::get("/$page", fn () => response()->view("legal.$page", [
            'contato' => config('cronos.contact_email'),
        ])->header('X-Content-Type-Options', 'nosniff'));
    }
};

Route::domain(config('cronos.api_host'))->group(function () use ($authRoutes): void {
    Route::get('/api/health', fn () => response()->json(['ok' => true]));
    Route::get('/api/editais-premium-gratis', [CatalogController::class, 'index']);
    Route::get('/catalog.json', [CatalogController::class, 'asset'])->defaults('path','catalog.json');
    Route::get('/premium/{path}', [CatalogController::class, 'asset'])->where('path', '.*');
    Route::get('/{path}', [CatalogController::class, 'asset'])
        ->where('path', '(?!(?:api|premium)/)[a-zA-Z0-9._/-]+\\.(?:json|png|jpe?g)');
    $authRoutes();
    Route::middleware(LegacyRequestPolicy::class)->group(function (): void {
        Route::post('/api/leads', [LeadController::class, 'store']);
        Route::get('/api/meus-editais-premium', [CatalogController::class, 'myEditais']);
        Route::get('/api/premium/cota', [QuotaController::class, 'status']);
        Route::post('/api/premium/cota', [QuotaController::class, 'consume']);
        Route::post('/api/licenca/status', [LicenseController::class, 'status']);
        // Correção por IA (#35) e ranking (#38): desligados até a configuração do servidor.
        Route::get('/api/premium/correcao', [CorrectionController::class, 'availability']);
        Route::post('/api/premium/correcao', [CorrectionController::class, 'correct'])->middleware('throttle:10,1');
        Route::get('/api/premium/ranking', [RankingController::class, 'availability']);
        Route::middleware('throttle:30,1')->group(function (): void {
            Route::post('/api/premium/ranking', [RankingController::class, 'submit']);
            Route::post('/api/premium/ranking/consulta', [RankingController::class, 'leaderboard']);
            Route::post('/api/premium/ranking/sair', [RankingController::class, 'forget']);
        });
        Route::get('/api/minha-licenca', [LicenseController::class, 'show']);
        Route::post('/api/minha-licenca', [LicenseController::class, 'register']);
        Route::get('/api/dispositivo/notificacoes-editais', [DeviceNotificationController::class, 'index']);
        Route::patch('/api/dispositivo/notificacoes-editais/{id}/lida', [DeviceNotificationController::class, 'read'])
            ->whereNumber('id');
    });
});

Route::domain(config('cronos.admin_host'))->group(function () use ($authRoutes): void {
    $authRoutes();
    Route::get('/api/meus-editais-premium', [CatalogController::class, 'myEditais']);
    Route::middleware(LegacyRequestPolicy::class)->group(function (): void {
        Route::get('/api/minha-licenca', [LicenseController::class, 'show']);
        Route::post('/api/minha-licenca', [LicenseController::class, 'register']);
    });
    Route::middleware([LegacyRequestPolicy::class, RequireAdmin::class])->group(function (): void {
        Route::get('/api/admin/configuracoes', [SettingsController::class, 'index']);
        Route::put('/api/admin/configuracoes', [SettingsController::class, 'update']);
        Route::get('/api/admin/leads', [LeadsController::class, 'index']);
        Route::get('/api/admin/leads.csv', [LeadsController::class, 'export']);
        Route::get('/api/admin/editais-candidatos', [CandidatesController::class, 'index']);
        Route::post('/api/admin/editais-candidatos/{id}/{action}', [CandidatesController::class, 'review'])
            ->where(['id'=>'[1-9][0-9]*','action'=>'aprovar|rejeitar']);
        Route::get('/api/admin/editais', [EditaisController::class, 'index']);
        Route::post('/api/admin/editais', [EditaisController::class, 'store']);
        Route::put('/api/admin/editais/{id}', [EditaisController::class, 'update'])->where('id', '[a-z0-9-]+');
        Route::delete('/api/admin/editais/{id}', [EditaisController::class, 'destroy'])->where('id', '[a-z0-9-]+');
        Route::get('/api/admin/usuarios', [UsersController::class, 'index']);
        Route::post('/api/admin/usuarios', [UsersController::class, 'store']);
        Route::put('/api/admin/usuarios/{id}', [UsersController::class, 'update'])->whereNumber('id');
        Route::post('/api/admin/usuarios/{id}/liberar', [UsersController::class, 'grant'])->whereNumber('id');
        Route::post('/api/admin/usuarios/{id}/renovar', [UsersController::class, 'renew'])->whereNumber('id');
        Route::put('/api/admin/usuarios/{id}/dispositivo', [UsersController::class, 'device'])->whereNumber('id');
        Route::post('/api/admin/usuarios/{id}/notificacoes-editais', [NotificationsController::class, 'store'])
            ->whereNumber('id');
    });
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
