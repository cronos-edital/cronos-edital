<?php

namespace App\Providers;

use Illuminate\Http\Middleware\TrustProxies;
use Illuminate\Http\Request;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        // '*' confiaria em qualquer cliente e deixaria forjar o IP do limite de login.
        $proxies = array_values(array_diff(config('cronos.trusted_proxies', []), ['*', '**']));
        TrustProxies::at($proxies);
        // O host não vem de cabeçalho encaminhado: as rotas são separadas por domínio.
        TrustProxies::withHeaders(Request::HEADER_X_FORWARDED_FOR | Request::HEADER_X_FORWARDED_PROTO);
    }
}
