<?php

namespace Tests\Feature;

use Tests\TestCase;

class HostRoutingTest extends TestCase
{
    public function test_api_health_is_only_available_on_api_host(): void
    {
        $this->getJson('https://api.tapiocageek.com.br/api/health')->assertOk()->assertExactJson(['ok' => true]);
        $this->getJson('https://admin.tapiocageek.com.br/api/health')->assertNotFound();
        $this->getJson('https://unrelated.example/api/health')->assertNotFound();
    }

    public function test_admin_routes_do_not_exist_on_api_host(): void
    {
        $this->getJson('https://api.tapiocageek.com.br/api/admin/usuarios')->assertNotFound();
        $this->get('https://api.tapiocageek.com.br/')->assertNotFound();
    }

    public function test_panel_is_served_only_on_admin_host(): void
    {
        $response = $this->get('https://admin.tapiocageek.com.br/')->assertOk();
        $this->assertStringContainsString('Central de licenças', $response->baseResponse->getFile()->getContent());
        $this->get('https://unrelated.example/')->assertNotFound();
    }

    public function test_admin_assets_are_not_accessible_on_api_host(): void
    {
        $this->get('https://admin.tapiocageek.com.br/app.js')->assertOk()
            ->assertHeader('content-type', 'application/javascript');
        $this->get('https://api.tapiocageek.com.br/app.js')->assertNotFound();
        $this->get('https://admin.tapiocageek.com.br/.env')->assertNotFound();
        $this->get('https://admin.tapiocageek.com.br/vendor/../../.env')->assertNotFound();
    }
}
