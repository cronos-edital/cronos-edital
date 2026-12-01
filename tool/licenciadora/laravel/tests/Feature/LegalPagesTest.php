<?php

namespace Tests\Feature;

use Tests\TestCase;

class LegalPagesTest extends TestCase
{
    public function test_pages_use_the_configured_contact_and_describe_only_enabled_features(): void
    {
        config(['cronos.contact_email' => 'privacidade@example.com', 'cronos.correction.enabled' => false,
            'cronos.ranking_enabled' => false]);
        foreach (['privacidade', 'termos', 'excluir-conta'] as $page) {
            $this->get("https://api.tapiocageek.com.br/$page")->assertOk()
                ->assertSee('mailto:privacidade@example.com', false)->assertSee(':root { color-scheme', false);
        }
        $this->get('https://api.tapiocageek.com.br/privacidade')->assertDontSee('Anthropic')->assertDontSee('Ranking por concurso');
        config(['cronos.correction.enabled' => true, 'cronos.ranking_enabled' => true]);
        $this->get('https://api.tapiocageek.com.br/privacidade')->assertSee('Anthropic')->assertSee('Ranking por concurso');
    }

    public function test_no_dead_contact_link_without_configuration(): void
    {
        config(['cronos.contact_email' => '']);
        $this->get('https://api.tapiocageek.com.br/privacidade')->assertOk()->assertDontSee('mailto:', false);
    }
}
